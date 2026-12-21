using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using PrintServer.Api.Models;
using PrintServer.Api.Services;

namespace PrintServer.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class FilesController(
    FileDetectorService detector,
    DocumentConverterService converter,
    UploadedFileStore fileStore,
    IOptions<PrintServerOptions> options,
    ILogger<FilesController> logger) : ControllerBase
{
    [HttpPost("upload")]
    [RequestSizeLimit(104_857_600)] // 100 MB hard cap
    public async Task<ActionResult<UploadInspectResponse>> Upload(IFormFile file, CancellationToken ct)
    {
        var result = await ProcessSingleFileAsync(file, ct);
        if (!result.Success || result.File is null)
            return BadRequest(new { message = result.Error ?? "خطا در پردازش فایل." });

        return Ok(result.File);
    }

    [HttpPost("upload-batch")]
    [RequestSizeLimit(262_144_000)] // 250 MB batch cap
    public async Task<ActionResult<List<BatchUploadItemResult>>> UploadBatch([FromForm] List<IFormFile> files, CancellationToken ct)
    {
        if (files is null || files.Count == 0)
            return BadRequest(new { message = "هیچ فایلی انتخاب نشده است." });

        var results = new List<BatchUploadItemResult>(files.Count);
        foreach (var file in files)
        {
            results.Add(await ProcessSingleFileAsync(file, ct));
        }

        return Ok(results);
    }

    private async Task<BatchUploadItemResult> ProcessSingleFileAsync(IFormFile? file, CancellationToken ct)
    {
        if (file is null || file.Length == 0)
            return new BatchUploadItemResult { FileName = file?.FileName ?? "نامشخص", Success = false, Error = "فایل خالی است." };

        var maxBytes = options.Value.MaxFileSizeMb * 1024L * 1024L;
        if (file.Length > maxBytes)
            return new BatchUploadItemResult { FileName = file.FileName, Success = false, Error = $"حداکثر حجم مجاز فایل {options.Value.MaxFileSizeMb} مگابایت است." };

        var fileId = Guid.NewGuid().ToString("N");
        var jobDir = fileStore.CreateJobDirectory(fileId);

        // Read header bytes for magic-byte detection
        var header = new byte[Math.Min(512, file.Length)];
        await using (var s = file.OpenReadStream())
        {
            var read = 0;
            while (read < header.Length)
            {
                var n = await s.ReadAsync(header.AsMemory(read, header.Length - read), ct);
                if (n == 0) break;
                read += n;
            }
        }

        var detected = detector.Detect(file.FileName, header, file.ContentType);
        if (detected.Category == "Unknown")
            return new BatchUploadItemResult
            {
                FileName = file.FileName,
                Success = false,
                Error = "فرمت فایل شناسایی نشد. فرمت‌های مجاز: PDF، فایل‌های آفیس، تصاویر و TXT."
            };

        var safeName = Path.GetFileNameWithoutExtension(file.FileName);
        if (string.IsNullOrWhiteSpace(safeName)) safeName = "document";
        foreach (var ch in Path.GetInvalidFileNameChars())
            safeName = safeName.Replace(ch, '_');

        var storedPath = Path.Combine(jobDir, safeName + detected.Extension);
        await using (var fs = System.IO.File.Create(storedPath))
        {
            await file.CopyToAsync(fs, ct);
        }

        string? pdfPath;
        int pageCount;
        string? warning;

        try
        {
            var converted = await converter.ConvertToPdfAsync(storedPath, detected.Category, jobDir, ct);
            pdfPath = converted.PdfPath;
            pageCount = converted.PageCount;
            warning = converted.Warning;
        }
        catch (Exception ex)
        {
            return new BatchUploadItemResult { FileName = file.FileName, Success = false, Error = ex.Message };
        }

        var record = new StagedFileRecord(
            FileId: fileId,
            OriginalFileName: file.FileName,
            DetectedCategory: detected.Category,
            ContentType: detected.ContentType,
            FileSizeBytes: file.Length,
            StoredFilePath: storedPath,
            PdfFilePath: pdfPath,
            PageCount: pageCount,
            CreatedAt: DateTime.UtcNow
        );
        fileStore.Register(record);

        return new BatchUploadItemResult
        {
            FileName = file.FileName,
            Success = true,
            File = new UploadInspectResponse
            {
                FileId = fileId,
                FileName = file.FileName,
                DetectedCategory = detected.Category,
                ContentType = detected.ContentType,
                FileSizeBytes = file.Length,
                PageCount = pageCount,
                PreviewAvailable = !string.IsNullOrEmpty(pdfPath) && System.IO.File.Exists(pdfPath),
                PreviewUrl = $"/api/files/{fileId}/preview",
                Warning = warning
            }
        };
    }

    [HttpPost("quick-share")]
    [RequestSizeLimit(262_144_000)]
    public async Task<IActionResult> QuickShare(CancellationToken ct)
    {
        var ids = new List<string>();

        if (Request.HasFormContentType)
        {
            var form = await Request.ReadFormAsync(ct);

            foreach (var f in form.Files)
            {
                var res = await ProcessSingleFileAsync(f, ct);
                if (res.Success && res.File is not null)
                    ids.Add(res.File.FileId);
                else
                    logger.LogWarning("QuickShare rejected file {Name} ({CT}, {Len}B): {Err}", f.FileName, f.ContentType, f.Length, res.Error);
            }

            // If iPhone Shortcut sent plain text via a Form field instead of a File
            if (ids.Count == 0 && form.Count > 0)
            {
                var combined = string.Join("\n\n", form.SelectMany(kv => kv.Value).Where(v => !string.IsNullOrWhiteSpace(v)));
                if (!string.IsNullOrWhiteSpace(combined))
                {
                    var bytes = System.Text.Encoding.UTF8.GetBytes(combined);
                    using var ms = new MemoryStream(bytes);
                    var txtFormFile = new FormFile(ms, 0, bytes.Length, "files", $"shared-{DateTime.Now:HHmmss}.txt")
                    {
                        Headers = new HeaderDictionary(),
                        ContentType = "text/plain; charset=utf-8"
                    };
                    var res = await ProcessSingleFileAsync(txtFormFile, ct);
                    if (res.Success && res.File is not null)
                        ids.Add(res.File.FileId);
                }
            }
        }
        else
        {
            // Support iPhone Shortcuts "Request Body: File" (raw binary stream)
            using var ms = new MemoryStream();
            await Request.Body.CopyToAsync(ms, ct);
            if (ms.Length > 0)
            {
                ms.Position = 0;
                var fileName = Request.Headers["X-File-Name"].FirstOrDefault();
                if (string.IsNullOrWhiteSpace(fileName))
                {
                    var extFromMime = Request.ContentType?.ToLowerInvariant() switch
                    {
                        var c when c is not null && c.Contains("pdf") => ".pdf",
                        var c when c is not null && c.Contains("jpeg") => ".jpg",
                        var c when c is not null && c.Contains("heic") => ".heic",
                        var c when c is not null && c.Contains("heif") => ".heif",
                        var c when c is not null && c.Contains("png") => ".png",
                        var c when c is not null && c.Contains("webp") => ".webp",
                        var c when c is not null && c.Contains("wordprocessingml") => ".docx",
                        var c when c is not null && c.Contains("spreadsheetml") => ".xlsx",
                        var c when c is not null && c.Contains("presentationml") => ".pptx",
                        var c when c is not null && c.Contains("text/plain") => ".txt",
                        _ => ""
                    };
                    fileName = $"iphone-file-{DateTime.Now:HHmmss}{extFromMime}";
                }

                var rawFormFile = new FormFile(ms, 0, ms.Length, "files", fileName)
                {
                    Headers = new HeaderDictionary(),
                    ContentType = Request.ContentType ?? "application/octet-stream"
                };
                var res = await ProcessSingleFileAsync(rawFormFile, ct);
                if (res.Success && res.File is not null)
                    ids.Add(res.File.FileId);
            }
        }

        if (ids.Count == 0)
            return BadRequest("هیچ فایل قابل چاپی دریافت نشد.");

        var clientIp = GetClientIp();
        fileStore.RememberRecentShare(clientIp, ids);

        var url = $"{Request.Scheme}://{Request.Host}/?fileIds={string.Join(",", ids)}";
        return Content(url, "text/plain");
    }

    [HttpGet("quick-share")]
    public IActionResult QuickShareRedirect()
    {
        var clientIp = GetClientIp();
        var recentIds = fileStore.ConsumeRecentShare(clientIp);
        if (recentIds is { Count: > 0 })
        {
            return Redirect($"/?fileIds={string.Join(",", recentIds)}");
        }
        return Redirect("/");
    }

    private string GetClientIp()
    {
        var forwarded = HttpContext.Request.Headers["X-Forwarded-For"].FirstOrDefault();
        if (!string.IsNullOrWhiteSpace(forwarded))
            return forwarded.Split(',')[0].Trim();

        var ip = HttpContext.Connection.RemoteIpAddress;
        if (ip is null) return "unknown";
        if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
        return ip.ToString();
    }

    [HttpGet("{fileId}/info")]
    public ActionResult<UploadInspectResponse> GetInfo(string fileId)
    {
        if (!fileStore.TryGet(fileId, out var record) || record is null)
            return NotFound(new { message = "فایل یافت نشد یا منقضی شده است." });

        return Ok(new UploadInspectResponse
        {
            FileId = record.FileId,
            FileName = record.OriginalFileName,
            DetectedCategory = record.DetectedCategory,
            ContentType = record.ContentType,
            FileSizeBytes = record.FileSizeBytes,
            PageCount = record.PageCount,
            PreviewAvailable = !string.IsNullOrEmpty(record.PdfFilePath) && System.IO.File.Exists(record.PdfFilePath),
            PreviewUrl = $"/api/files/{record.FileId}/preview"
        });
    }

    [HttpGet("{fileId}/preview")]
    public IActionResult Preview(string fileId)
    {
        if (!fileStore.TryGet(fileId, out var record) || record is null)
            return NotFound(new { message = "فایل یافت نشد یا منقضی شده است." });

        if (string.IsNullOrEmpty(record.PdfFilePath) || !System.IO.File.Exists(record.PdfFilePath))
            return NotFound(new { message = "پیش‌نمایش برای این فایل موجود نیست." });

        var stream = System.IO.File.OpenRead(record.PdfFilePath);
        return File(stream, "application/pdf", enableRangeProcessing: true);
    }
}
