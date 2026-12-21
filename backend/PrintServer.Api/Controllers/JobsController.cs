using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Data;
using PrintServer.Api.Hubs;
using PrintServer.Api.Models;
using PrintServer.Api.Services;

namespace PrintServer.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class JobsController(
    AppDbContext db,
    UploadedFileStore fileStore,
    PrintQueueService queue,
    IHubContext<PrintHub> hubContext) : ControllerBase
{
    [HttpGet]
    public async Task<ActionResult<List<PrintJob>>> GetJobs([FromQuery] int take = 100, [FromQuery] string? status = null, CancellationToken ct = default)
    {
        var query = db.PrintJobs.AsQueryable();
        if (!string.IsNullOrWhiteSpace(status))
            query = query.Where(j => j.Status == status);

        var jobs = await query
            .OrderByDescending(j => j.CreatedAt)
            .Take(Math.Clamp(take, 1, 500))
            .ToListAsync(ct);

        return Ok(jobs);
    }

    [HttpPost]
    public async Task<ActionResult<PrintJob>> CreateJob([FromBody] CreatePrintJobRequest req, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(req.FileId) || !fileStore.TryGet(req.FileId, out var staged) || staged is null)
            return BadRequest(new { message = "فایل آپلودشده یافت نشد یا منقضی شده است. لطفاً دوباره فایل را انتخاب کنید." });

        var printer = await db.RegisteredPrinters.FirstOrDefaultAsync(p => p.Id == req.PrinterId, ct);
        if (printer is null)
            return NotFound(new { message = "پرینتر انتخاب‌شده یافت نشد." });

        if (!printer.IsEnabled)
            return BadRequest(new { message = $"پرینتر «{printer.DisplayName}» در حال حاضر غیرفعال است." });

        var job = new PrintJob
        {
            PrinterId = printer.Id,
            PrinterSystemName = printer.SystemName,
            PrinterDisplayName = printer.DisplayName,
            OriginalFileName = staged.OriginalFileName,
            DetectedCategory = staged.DetectedCategory,
            ContentType = staged.ContentType,
            FileSizeBytes = staged.FileSizeBytes,
            StoredFilePath = staged.StoredFilePath,
            PdfFilePath = staged.PdfFilePath,
            TotalPages = staged.PageCount,
            Copies = Math.Clamp(req.Copies, 1, 999),
            PageRange = string.IsNullOrWhiteSpace(req.PageRange) ? null : req.PageRange.Trim(),
            Orientation = string.IsNullOrWhiteSpace(req.Orientation) ? "Auto" : req.Orientation,
            PaperSize = string.IsNullOrWhiteSpace(req.PaperSize) ? printer.DefaultPaperSize : req.PaperSize,
            ColorMode = string.IsNullOrWhiteSpace(req.ColorMode) ? "Color" : req.ColorMode,
            DuplexMode = string.IsNullOrWhiteSpace(req.DuplexMode) ? "Simplex" : req.DuplexMode,
            ScaleMode = string.IsNullOrWhiteSpace(req.ScaleMode) ? "Fit" : req.ScaleMode,
            FlipMode = string.IsNullOrWhiteSpace(req.FlipMode) ? "None" : req.FlipMode,
            SubmittedBy = GetClientIp(),
            Status = "Queued",
            CreatedAt = DateTime.UtcNow
        };

        db.PrintJobs.Add(job);
        await db.SaveChangesAsync(ct);

        await hubContext.Clients.All.SendAsync("JobUpdated", job, ct);
        await queue.EnqueueAsync(job.Id, ct);

        return CreatedAtAction(nameof(GetJobs), new { id = job.Id }, job);
    }

    [HttpPost("batch")]
    public async Task<ActionResult<List<PrintJob>>> CreateBatchJobs([FromBody] CreateBatchPrintJobsRequest req, CancellationToken ct)
    {
        if (req.FileIds is null || req.FileIds.Count == 0)
            return BadRequest(new { message = "هیچ فایلی برای چاپ انتخاب نشده است." });

        var printer = await db.RegisteredPrinters.FirstOrDefaultAsync(p => p.Id == req.PrinterId, ct);
        if (printer is null)
            return NotFound(new { message = "پرینتر انتخاب‌شده یافت نشد." });

        if (!printer.IsEnabled)
            return BadRequest(new { message = $"پرینتر «{printer.DisplayName}» در حال حاضر غیرفعال است." });

        var createdJobs = new List<PrintJob>();
        foreach (var fileId in req.FileIds)
        {
            if (string.IsNullOrWhiteSpace(fileId) || !fileStore.TryGet(fileId, out var staged) || staged is null)
                continue;

            var job = new PrintJob
            {
                PrinterId = printer.Id,
                PrinterSystemName = printer.SystemName,
                PrinterDisplayName = printer.DisplayName,
                OriginalFileName = staged.OriginalFileName,
                DetectedCategory = staged.DetectedCategory,
                ContentType = staged.ContentType,
                FileSizeBytes = staged.FileSizeBytes,
                StoredFilePath = staged.StoredFilePath,
                PdfFilePath = staged.PdfFilePath,
                TotalPages = staged.PageCount,
                Copies = Math.Clamp(req.Copies, 1, 999),
                PageRange = string.IsNullOrWhiteSpace(req.PageRange) ? null : req.PageRange.Trim(),
                Orientation = string.IsNullOrWhiteSpace(req.Orientation) ? "Auto" : req.Orientation,
                PaperSize = string.IsNullOrWhiteSpace(req.PaperSize) ? printer.DefaultPaperSize : req.PaperSize,
                ColorMode = string.IsNullOrWhiteSpace(req.ColorMode) ? "Color" : req.ColorMode,
                DuplexMode = string.IsNullOrWhiteSpace(req.DuplexMode) ? "Simplex" : req.DuplexMode,
                ScaleMode = string.IsNullOrWhiteSpace(req.ScaleMode) ? "Fit" : req.ScaleMode,
                FlipMode = string.IsNullOrWhiteSpace(req.FlipMode) ? "None" : req.FlipMode,
                SubmittedBy = GetClientIp(),
                Status = "Queued",
                CreatedAt = DateTime.UtcNow
            };

            db.PrintJobs.Add(job);
            createdJobs.Add(job);
        }

        if (createdJobs.Count == 0)
            return BadRequest(new { message = "فایل‌های انتخاب‌شده یافت نشدند یا منقضی شده‌اند." });

        await db.SaveChangesAsync(ct);

        foreach (var job in createdJobs)
        {
            await hubContext.Clients.All.SendAsync("JobUpdated", job, ct);
            await queue.EnqueueAsync(job.Id, ct);
        }

        return Ok(createdJobs);
    }

    [HttpPost("{id:guid}/reprint")]
    public async Task<ActionResult<PrintJob>> Reprint(Guid id, CancellationToken ct)
    {
        var original = await db.PrintJobs.FirstOrDefaultAsync(j => j.Id == id, ct);
        if (original is null)
            return NotFound(new { message = "کار چاپ یافت نشد." });

        if (string.IsNullOrWhiteSpace(original.PdfFilePath) || !System.IO.File.Exists(original.PdfFilePath))
            return BadRequest(new { message = "فایل این چاپ پاکسازی شده و دیگر برای چاپ مجدد موجود نیست." });

        var newJob = new PrintJob
        {
            PrinterId = original.PrinterId,
            PrinterSystemName = original.PrinterSystemName,
            PrinterDisplayName = original.PrinterDisplayName,
            OriginalFileName = original.OriginalFileName,
            DetectedCategory = original.DetectedCategory,
            ContentType = original.ContentType,
            FileSizeBytes = original.FileSizeBytes,
            StoredFilePath = original.StoredFilePath,
            PdfFilePath = original.PdfFilePath,
            TotalPages = original.TotalPages,
            Copies = original.Copies,
            PageRange = original.PageRange,
            Orientation = original.Orientation,
            PaperSize = original.PaperSize,
            ColorMode = original.ColorMode,
            DuplexMode = original.DuplexMode,
            ScaleMode = original.ScaleMode,
            FlipMode = original.FlipMode,
            SubmittedBy = GetClientIp(),
            Status = "Queued",
            CreatedAt = DateTime.UtcNow
        };

        db.PrintJobs.Add(newJob);
        await db.SaveChangesAsync(ct);

        await hubContext.Clients.All.SendAsync("JobUpdated", newJob, ct);
        await queue.EnqueueAsync(newJob.Id, ct);

        return Ok(newJob);
    }

    [HttpPost("{id:guid}/cancel")]
    public async Task<IActionResult> Cancel(Guid id, CancellationToken ct)
    {
        var job = await db.PrintJobs.FirstOrDefaultAsync(j => j.Id == id, ct);
        if (job is null)
            return NotFound(new { message = "کار چاپ یافت نشد." });

        if (job.Status is "Completed" or "Failed" or "Cancelled")
            return BadRequest(new { message = "این کار قبلاً به پایان رسیده است." });

        job.Status = "Cancelled";
        job.CompletedAt = DateTime.UtcNow;
        await db.SaveChangesAsync(ct);

        await hubContext.Clients.All.SendAsync("JobUpdated", job, ct);
        return Ok(job);
    }

    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> DeleteJob(Guid id, CancellationToken ct)
    {
        var job = await db.PrintJobs.FirstOrDefaultAsync(j => j.Id == id, ct);
        if (job is null)
            return NotFound();

        db.PrintJobs.Remove(job);
        await db.SaveChangesAsync(ct);
        return NoContent();
    }

    private string GetClientIp()
    {
        var forwarded = HttpContext.Request.Headers["X-Forwarded-For"].FirstOrDefault();
        if (!string.IsNullOrWhiteSpace(forwarded))
            return forwarded.Split(',')[0].Trim();

        var ip = HttpContext.Connection.RemoteIpAddress;
        if (ip is null) return "نامشخص";
        if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
        return ip.ToString();
    }
}
