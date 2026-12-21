using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Extensions.Options;
using Openize.Heic.Decoder;
using PDFtoImage;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
using SkiaSharp;

namespace PrintServer.Api.Services;

public record ConversionResult(string PdfPath, int PageCount, string? Warning = null);

public class DocumentConverterService(
    IOptions<PrintServerOptions> options,
    CadToPdfRenderer cadRenderer,
    OpenXmlToPdfRenderer openXmlRenderer,
    LegacyOfficeToPdfRenderer legacyOfficeRenderer,
    ILogger<DocumentConverterService> logger)
{
    private readonly PrintServerOptions _options = options.Value;

    public string? FindLibreOfficePath()
    {
        if (!string.IsNullOrWhiteSpace(_options.LibreOfficePath) && File.Exists(_options.LibreOfficePath))
            return _options.LibreOfficePath;

        string[] candidates =
        [
            @"C:\Program Files\LibreOffice\program\soffice.exe",
            @"C:\Program Files (x86)\LibreOffice\program\soffice.exe",
        ];

        foreach (var path in candidates)
        {
            if (File.Exists(path)) return path;
        }

        // Check PATH
        var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
        foreach (var dir in pathEnv.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
        {
            var full = Path.Combine(dir.Trim(), "soffice.exe");
            if (File.Exists(full)) return full;
        }

        return null;
    }

    public (string? Path, string? EngineName) FindCadConverter()
    {
        if (!string.IsNullOrWhiteSpace(_options.CadConverterPath) && File.Exists(_options.CadConverterPath))
        {
            var fileName = System.IO.Path.GetFileName(_options.CadConverterPath).ToLowerInvariant();
            var name = fileName.Contains("accoreconsole") ? "AutoCAD" : fileName.Contains("dwg2pdf") ? "QCAD" : "CAD Converter";
            return (_options.CadConverterPath, name);
        }

        // 1. Check QCAD (dwg2pdf.bat)
        string[] qcadCandidates =
        [
            @"C:\Program Files\QCAD\dwg2pdf.bat",
            @"C:\Program Files (x86)\QCAD\dwg2pdf.bat",
            @"C:\Program Files\QCADCAM\dwg2pdf.bat"
        ];
        foreach (var p in qcadCandidates)
        {
            if (File.Exists(p)) return (p, "QCAD");
        }

        // 2. Check installed Autodesk AutoCAD Core Console (accoreconsole.exe)
        var autodeskDir = @"C:\Program Files\Autodesk";
        if (Directory.Exists(autodeskDir))
        {
            try
            {
                var found = Directory
                    .GetDirectories(autodeskDir, "AutoCAD*")
                    .OrderByDescending(d => d)
                    .Select(d => System.IO.Path.Combine(d, "accoreconsole.exe"))
                    .FirstOrDefault(File.Exists);

                if (found is not null)
                    return (found, "AutoCAD");
            }
            catch
            {
                // Ignore permission errors scanning Program Files
            }
        }

        return ("built-in", "ACadSharp (داخلی - رایگان)");
    }

    public async Task<ConversionResult> ConvertToPdfAsync(string inputPath, string category, string outputDirectory, CancellationToken ct = default)
    {
        Directory.CreateDirectory(outputDirectory);
        var pdfPath = Path.Combine(outputDirectory, $"{Path.GetFileNameWithoutExtension(inputPath)}_converted.pdf");

        switch (category)
        {
            case "PDF":
                File.Copy(inputPath, pdfPath, overwrite: true);
                break;

            case "Image":
                ConvertImageToPdf(inputPath, pdfPath);
                break;

            case "Text":
                await ConvertTextToPdfAsync(inputPath, pdfPath, ct);
                break;

            case "Office":
                pdfPath = await ConvertOfficeToPdfAsync(inputPath, outputDirectory, ct);
                break;

            case "CAD":
                pdfPath = await ConvertCadToPdfAsync(inputPath, outputDirectory, ct);
                break;

            default:
                throw new NotSupportedException($"فرمت فایل پشتیبانی نمی‌شود ({Path.GetExtension(inputPath)}).");
        }

        var pageCount = GetPdfPageCount(pdfPath);
        return new ConversionResult(pdfPath, pageCount);
    }

    public int GetPdfPageCount(string pdfPath)
    {
        using var stream = File.OpenRead(pdfPath);
        return Conversion.GetPageCount(stream);
    }

    private void ConvertImageToPdf(string imagePath, string outputPdfPath)
    {
        byte[] pngBytes;
        bool isLandscape;

        var ext = System.IO.Path.GetExtension(imagePath).ToLowerInvariant();
        var useHeic = ext is ".heic" or ".heif";

        if (!useHeic)
        {
            using var bitmap = SKBitmap.Decode(imagePath);
            if (bitmap is not null)
            {
                isLandscape = bitmap.Width > bitmap.Height;
                using var image = SKImage.FromBitmap(bitmap);
                using var encoded = image.Encode(SKEncodedImageFormat.Png, 100);
                pngBytes = encoded.ToArray();
            }
            else
            {
                useHeic = true;
                pngBytes = [];
                isLandscape = false;
            }
        }
        else
        {
            pngBytes = [];
            isLandscape = false;
        }

        if (useHeic)
        {
            using var fs = File.OpenRead(imagePath);
            var heic = HeicImage.Load(fs);
            var w = (int)heic.Width;
            var h = (int)heic.Height;
            var bgra = heic.GetByteArray(PixelFormat.Bgra32);
            isLandscape = w > h;

            var info = new SKImageInfo(w, h, SKColorType.Bgra8888, SKAlphaType.Unpremul);
            using var skBitmap = new SKBitmap(info);
            Marshal.Copy(bgra, 0, skBitmap.GetPixels(), bgra.Length);
            using var skImage = SKImage.FromBitmap(skBitmap);
            using var encoded = skImage.Encode(SKEncodedImageFormat.Png, 100);
            pngBytes = encoded.ToArray();
        }

        Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(isLandscape ? PageSizes.A4.Landscape() : PageSizes.A4.Portrait());
                page.Margin(10, Unit.Millimetre);
                page.PageColor(Colors.White);

                page.Content()
                    .AlignCenter()
                    .AlignMiddle()
                    .Image(pngBytes)
                    .FitArea();
            });
        }).GeneratePdf(outputPdfPath);
    }

    private async Task ConvertTextToPdfAsync(string textPath, string outputPdfPath, CancellationToken ct)
    {
        var rawBytes = await File.ReadAllBytesAsync(textPath, ct);
        var text = DecodeText(rawBytes);
        var isRtl = ContainsPersianOrArabic(text);
        var fontFamily = PickTextFont();

        Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(PageSizes.A4);
                page.Margin(18, Unit.Millimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontFamily(fontFamily).FontSize(11).LineHeight(1.6f));

                if (isRtl)
                    page.ContentFromRightToLeft();

                page.Content().Column(col =>
                {
                    col.Item().Text(text);
                });

                page.Footer().AlignCenter().Text(x =>
                {
                    x.Span("صفحه ");
                    x.CurrentPageNumber();
                    x.Span(" از ");
                    x.TotalPages();
                });
            });
        }).GeneratePdf(outputPdfPath);
    }

    private async Task<string> ConvertOfficeToPdfAsync(string inputPath, string outputDirectory, CancellationToken ct)
    {
        var soffice = FindLibreOfficePath();
        if (string.IsNullOrEmpty(soffice))
        {
            var ext = System.IO.Path.GetExtension(inputPath).ToLowerInvariant();
            if (openXmlRenderer.CanHandleExtension(ext))
            {
                var pdfOut = System.IO.Path.Combine(outputDirectory, $"{System.IO.Path.GetFileNameWithoutExtension(inputPath)}_office.pdf");
                await Task.Run(() => openXmlRenderer.ConvertToPdf(inputPath, pdfOut), ct);
                return pdfOut;
            }

            if (legacyOfficeRenderer.CanHandleExtension(ext))
            {
                var pdfOut = System.IO.Path.Combine(outputDirectory, $"{System.IO.Path.GetFileNameWithoutExtension(inputPath)}_legacy.pdf");
                await Task.Run(() => legacyOfficeRenderer.ConvertToPdf(inputPath, pdfOut), ct);
                return pdfOut;
            }

            throw new InvalidOperationException(
                $"تبدیل فایل با فرمت {ext} به صورت داخلی پشتیبانی نشد. در صورت نیاز می‌توانید LibreOffice را روی سرور نصب کنید.");
        }

        // Use an isolated user profile directory so parallel conversions never collide on LibreOffice lock files
        var profileDir = Path.Combine(Path.GetTempPath(), "PrintServerLO", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(profileDir);

        try
        {
            var profileUri = new Uri(profileDir).AbsoluteUri;
            var psi = new ProcessStartInfo
            {
                FileName = soffice,
                Arguments = $"-env:UserInstallation={profileUri} --headless --norestore --convert-to pdf --outdir \"{outputDirectory}\" \"{inputPath}\"",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            };

            using var process = Process.Start(psi)
                ?? throw new InvalidOperationException("اجرای LibreOffice با خطا مواجه شد.");

            using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeoutCts.CancelAfter(TimeSpan.FromSeconds(90));

            await process.WaitForExitAsync(timeoutCts.Token);

            var expectedPdf = Path.Combine(outputDirectory, Path.GetFileNameWithoutExtension(inputPath) + ".pdf");
            if (process.ExitCode != 0 || !File.Exists(expectedPdf))
            {
                var stderr = await process.StandardError.ReadToEndAsync(ct);
                logger.LogError("LibreOffice conversion failed (exit {Code}): {Err}", process.ExitCode, stderr);
                throw new InvalidOperationException($"تبدیل فایل آفیس به PDF ناموفق بود: {stderr}");
            }

            return expectedPdf;
        }
        finally
        {
            try
            {
                if (Directory.Exists(profileDir))
                    Directory.Delete(profileDir, recursive: true);
            }
            catch
            {
                // Ignore temp profile cleanup errors
            }
        }
    }

    private async Task<string> ConvertCadToPdfAsync(string inputPath, string outputDirectory, CancellationToken ct)
    {
        var ext = System.IO.Path.GetExtension(inputPath).ToLowerInvariant();
        var outputPdf = System.IO.Path.Combine(outputDirectory, $"{System.IO.Path.GetFileNameWithoutExtension(inputPath)}_cad.pdf");
        var (cadPath, engine) = FindCadConverter();

        // 1. QCAD (dwg2pdf.bat) supports both DWG and DXF cleanly
        if (!string.IsNullOrEmpty(cadPath) && engine == "QCAD")
        {
            var psi = new ProcessStartInfo
            {
                FileName = "cmd.exe",
                Arguments = $"/c \"\"{cadPath}\" -a -f -o \"{outputPdf}\" \"{inputPath}\"\"",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            };

            using var process = Process.Start(psi)
                ?? throw new InvalidOperationException("اجرای مبدل QCAD با خطا مواجه شد.");

            using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeoutCts.CancelAfter(TimeSpan.FromSeconds(120));
            await process.WaitForExitAsync(timeoutCts.Token);

            if (process.ExitCode == 0 && File.Exists(outputPdf))
                return outputPdf;

            var stderr = await process.StandardError.ReadToEndAsync(ct);
            throw new InvalidOperationException($"تبدیل فایل AutoCAD با QCAD ناموفق بود: {stderr}");
        }

        // 2. AutoCAD Core Console (accoreconsole.exe) native plotting to PDF
        if (!string.IsNullOrEmpty(cadPath) && engine == "AutoCAD")
        {
            var scriptPath = System.IO.Path.Combine(outputDirectory, "plot_to_pdf.scr");
            var pdfPathEscaped = outputPdf.Replace('\\', '/');
            var scriptContent = string.Join("\r\n", [
                "-PLOT",
                "Y",
                "",
                "DWG To PDF.pc3",
                "ISO full bleed A4 (210.00 x 297.00 MM)",
                "Millimeters",
                "Landscape",
                "No",
                "Extents",
                "Fit",
                "Center",
                "Yes",
                "acad.ctb",
                "Yes",
                "As displayed",
                pdfPathEscaped,
                "No",
                "Yes",
                "QUIT",
                "Y"
            ]);
            await File.WriteAllTextAsync(scriptPath, scriptContent, ct);

            var psi = new ProcessStartInfo
            {
                FileName = cadPath,
                Arguments = $"/i \"{inputPath}\" /s \"{scriptPath}\" /l en-US",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            };

            using var process = Process.Start(psi)
                ?? throw new InvalidOperationException("اجرای AutoCAD Core Console با خطا مواجه شد.");

            using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeoutCts.CancelAfter(TimeSpan.FromSeconds(120));
            await process.WaitForExitAsync(timeoutCts.Token);

            if (File.Exists(outputPdf))
                return outputPdf;

            var stderr = await process.StandardError.ReadToEndAsync(ct);
            throw new InvalidOperationException($"تبدیل نقشه با AutoCAD ناموفق بود: {stderr}");
        }

        // 3. DXF fallback via LibreOffice if installed
        if (ext == ".dxf" && !string.IsNullOrEmpty(FindLibreOfficePath()))
        {
            return await ConvertOfficeToPdfAsync(inputPath, outputDirectory, ct);
        }

        // 4. Built-in zero-dependency pure-.NET ACadSharp vector PDF renderer (supports DWG & DXF!)
        await Task.Run(() => cadRenderer.ConvertToPdf(inputPath, outputPdf), ct);
        return outputPdf;
    }

    private static string DecodeText(byte[] bytes)
    {
        if (bytes.Length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF)
            return Encoding.UTF8.GetString(bytes, 3, bytes.Length - 3);
        if (bytes.Length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE)
            return Encoding.Unicode.GetString(bytes, 2, bytes.Length - 2);
        if (bytes.Length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF)
            return Encoding.BigEndianUnicode.GetString(bytes, 2, bytes.Length - 2);

        return Encoding.UTF8.GetString(bytes);
    }

    private static bool ContainsPersianOrArabic(string text)
    {
        foreach (var ch in text)
        {
            if (ch >= 0x0600 && ch <= 0x06FF)
                return true;
        }
        return false;
    }

    private static string PickTextFont()
    {
        // Tahoma & Segoe UI are standard on Windows Server and support Persian glyphs cleanly
        return "Tahoma";
    }
}
