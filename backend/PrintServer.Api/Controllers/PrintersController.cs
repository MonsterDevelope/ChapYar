using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Data;
using PrintServer.Api.Models;
using PrintServer.Api.Services;

namespace PrintServer.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class PrintersController(
    AppDbContext db,
    WindowsPrinterService printerService,
    PrinterAutoSyncService autoSyncService) : ControllerBase
{
    [HttpPost("sync")]
    public async Task<IActionResult> SyncSystemPrinters(CancellationToken ct)
    {
        var added = await autoSyncService.SyncNowAsync(ct);
        return Ok(new { added, message = added > 0 ? $"{added} پرینتر جدید به‌صورت خودکار شناسایی و اضافه شد." : "تمام پرینترهای سیستم قبلاً شناسایی شده‌اند." });
    }
    [HttpGet("system")]
    public async Task<ActionResult<List<SystemPrinterDto>>> GetSystemPrinters(CancellationToken ct)
    {
        var registered = await db.RegisteredPrinters
            .Select(p => p.SystemName)
            .ToListAsync(ct);

        var set = new HashSet<string>(registered, StringComparer.OrdinalIgnoreCase);
        var printers = printerService.DiscoverSystemPrinters(set);
        return Ok(printers);
    }

    [HttpGet]
    public async Task<ActionResult<List<RegisteredPrinterDto>>> GetRegisteredPrinters([FromQuery] bool onlyEnabled = false, CancellationToken ct = default)
    {
        var query = db.RegisteredPrinters.AsQueryable();
        if (onlyEnabled)
            query = query.Where(p => p.IsEnabled);

        var list = await query
            .OrderByDescending(p => p.IsDefault)
            .ThenBy(p => p.DisplayName)
            .ToListAsync(ct);

        var dtos = list.Select(p =>
        {
            var live = printerService.GetPrinterLiveInfo(p.SystemName);
            return new RegisteredPrinterDto(
                p.Id,
                p.SystemName,
                p.DisplayName,
                p.Description,
                p.Location,
                p.IsDefault,
                p.IsEnabled,
                live.SupportsColor || p.SupportsColor,
                live.SupportsDuplex || p.SupportsDuplex,
                p.DefaultPaperSize,
                live.Status,
                live.IsOffline,
                live.PaperSizes,
                p.CreatedAt
            );
        }).ToList();

        return Ok(dtos);
    }

    [HttpPost]
    public async Task<ActionResult<RegisteredPrinterDto>> RegisterPrinter([FromBody] RegisterPrinterRequest req, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(req.SystemName))
            return BadRequest(new { message = "نام سیستمی پرینتر الزامی است." });

        var exists = await db.RegisteredPrinters
            .AnyAsync(p => p.SystemName.ToLower() == req.SystemName.Trim().ToLower(), ct);
        if (exists)
            return Conflict(new { message = "این پرینتر قبلاً معرفی شده است." });

        var live = printerService.GetPrinterLiveInfo(req.SystemName.Trim());
        var hasAny = await db.RegisteredPrinters.AnyAsync(ct);

        if (req.IsDefault || !hasAny)
        {
            await db.RegisteredPrinters.ExecuteUpdateAsync(s => s.SetProperty(p => p.IsDefault, false), ct);
        }

        var entity = new RegisteredPrinter
        {
            SystemName = req.SystemName.Trim(),
            DisplayName = string.IsNullOrWhiteSpace(req.DisplayName) ? req.SystemName.Trim() : req.DisplayName.Trim(),
            Description = req.Description?.Trim(),
            Location = req.Location?.Trim(),
            IsDefault = req.IsDefault || !hasAny,
            IsEnabled = req.IsEnabled,
            SupportsColor = live.SupportsColor,
            SupportsDuplex = live.SupportsDuplex,
            DefaultPaperSize = string.IsNullOrWhiteSpace(req.DefaultPaperSize) ? "A4" : req.DefaultPaperSize.Trim()
        };

        db.RegisteredPrinters.Add(entity);
        await db.SaveChangesAsync(ct);

        return CreatedAtAction(nameof(GetRegisteredPrinters), new { id = entity.Id }, new RegisteredPrinterDto(
            entity.Id, entity.SystemName, entity.DisplayName, entity.Description, entity.Location,
            entity.IsDefault, entity.IsEnabled, entity.SupportsColor, entity.SupportsDuplex,
            entity.DefaultPaperSize, live.Status, live.IsOffline, live.PaperSizes, entity.CreatedAt
        ));
    }

    [HttpPut("{id:int}")]
    public async Task<ActionResult<RegisteredPrinterDto>> UpdatePrinter(int id, [FromBody] UpdatePrinterRequest req, CancellationToken ct)
    {
        var entity = await db.RegisteredPrinters.FirstOrDefaultAsync(p => p.Id == id, ct);
        if (entity is null)
            return NotFound(new { message = "پرینتر یافت نشد." });

        if (req.IsDefault)
        {
            await db.RegisteredPrinters
                .Where(p => p.Id != id)
                .ExecuteUpdateAsync(s => s.SetProperty(p => p.IsDefault, false), ct);
        }

        entity.DisplayName = string.IsNullOrWhiteSpace(req.DisplayName) ? entity.SystemName : req.DisplayName.Trim();
        entity.Description = req.Description?.Trim();
        entity.Location = req.Location?.Trim();
        entity.IsDefault = req.IsDefault;
        entity.IsEnabled = req.IsEnabled;
        entity.DefaultPaperSize = string.IsNullOrWhiteSpace(req.DefaultPaperSize) ? "A4" : req.DefaultPaperSize.Trim();

        await db.SaveChangesAsync(ct);

        var live = printerService.GetPrinterLiveInfo(entity.SystemName);
        return Ok(new RegisteredPrinterDto(
            entity.Id, entity.SystemName, entity.DisplayName, entity.Description, entity.Location,
            entity.IsDefault, entity.IsEnabled, live.SupportsColor || entity.SupportsColor,
            live.SupportsDuplex || entity.SupportsDuplex, entity.DefaultPaperSize,
            live.Status, live.IsOffline, live.PaperSizes, entity.CreatedAt
        ));
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> DeletePrinter(int id, CancellationToken ct)
    {
        var entity = await db.RegisteredPrinters.FirstOrDefaultAsync(p => p.Id == id, ct);
        if (entity is null)
            return NotFound(new { message = "پرینتر یافت نشد." });

        db.RegisteredPrinters.Remove(entity);
        await db.SaveChangesAsync(ct);
        return NoContent();
    }

    [HttpPost("{id:int}/test")]
    public async Task<IActionResult> PrintTestPage(int id, CancellationToken ct)
    {
        var entity = await db.RegisteredPrinters.FirstOrDefaultAsync(p => p.Id == id, ct);
        if (entity is null)
            return NotFound(new { message = "پرینتر یافت نشد." });

        try
        {
            await printerService.PrintTestPageAsync(entity, ct);
            return Ok(new { message = $"صفحه آزمایشی به پرینتر «{entity.DisplayName}» ارسال شد." });
        }
        catch (Exception ex)
        {
            return BadRequest(new { message = $"ارسال صفحه آزمایشی ناموفق بود: {ex.Message}" });
        }
    }
}
