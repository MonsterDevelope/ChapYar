using System.Drawing;
using System.Drawing.Printing;
using System.Management;
using Microsoft.Extensions.Options;
using PDFtoImage;
using PrintServer.Api.Models;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
using SkiaSharp;

namespace PrintServer.Api.Services;

public class WindowsPrinterService(
    IOptions<PrintServerOptions> options,
    ILogger<WindowsPrinterService> logger)
{
    private readonly PrintServerOptions _options = options.Value;

    public List<SystemPrinterDto> DiscoverSystemPrinters(HashSet<string> registeredNames)
    {
        var result = new List<SystemPrinterDto>();
        var wmiMap = QueryWmiPrinters();

        foreach (string printerName in PrinterSettings.InstalledPrinters)
        {
            try
            {
                var settings = new PrinterSettings { PrinterName = printerName };
                wmiMap.TryGetValue(printerName, out var wmi);

                var paperSizes = new List<string>();
                foreach (PaperSize ps in settings.PaperSizes)
                {
                    if (!string.IsNullOrWhiteSpace(ps.PaperName) && !paperSizes.Contains(ps.PaperName))
                        paperSizes.Add(ps.PaperName);
                }

                if (paperSizes.Count == 0)
                    paperSizes.AddRange(["A4", "A5", "A3", "Letter"]);

                result.Add(new SystemPrinterDto(
                    SystemName: printerName,
                    DriverName: wmi?.DriverName ?? "Windows Printer Driver",
                    PortName: wmi?.PortName ?? "-",
                    Status: wmi?.StatusText ?? "آماده",
                    IsOffline: wmi?.IsOffline ?? false,
                    IsDefaultOnWindows: settings.IsDefaultPrinter,
                    IsRegistered: registeredNames.Contains(printerName),
                    SupportsColor: settings.SupportsColor,
                    SupportsDuplex: settings.CanDuplex,
                    PaperSizes: paperSizes
                ));
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "Could not inspect printer {PrinterName}", printerName);
            }
        }

        return result.OrderByDescending(p => p.IsDefaultOnWindows).ThenBy(p => p.SystemName).ToList();
    }

    public (string Status, bool IsOffline, bool SupportsColor, bool SupportsDuplex, List<string> PaperSizes) GetPrinterLiveInfo(string printerName)
    {
        var wmiMap = QueryWmiPrinters();
        wmiMap.TryGetValue(printerName, out var wmi);

        var settings = new PrinterSettings { PrinterName = printerName };
        if (!settings.IsValid)
            return ("یافت نشد (آفلاین)", true, false, false, ["A4"]);

        var paperSizes = new List<string>();
        foreach (PaperSize ps in settings.PaperSizes)
        {
            if (!string.IsNullOrWhiteSpace(ps.PaperName) && !paperSizes.Contains(ps.PaperName))
                paperSizes.Add(ps.PaperName);
        }

        return (
            wmi?.StatusText ?? "آماده",
            wmi?.IsOffline ?? false,
            settings.SupportsColor,
            settings.CanDuplex,
            paperSizes.Count > 0 ? paperSizes : ["A4", "A5", "A3", "Letter"]
        );
    }

    public Task PrintPdfAsync(PrintJob job, CancellationToken ct = default)
    {
        return Task.Run(() =>
        {
            if (string.IsNullOrWhiteSpace(job.PdfFilePath) || !File.Exists(job.PdfFilePath))
                throw new FileNotFoundException("فایل PDF آماده چاپ یافت نشد.");

            var pdfBytes = File.ReadAllBytes(job.PdfFilePath);
            using var countStream = new MemoryStream(pdfBytes);
            var totalPages = Conversion.GetPageCount(countStream);
            if (totalPages <= 0)
                throw new InvalidOperationException("فایل PDF هیچ صفحه‌ای ندارد.");

            var pagesToPrint = ParsePageRange(job.PageRange, totalPages);
            if (pagesToPrint.Count == 0)
                throw new InvalidOperationException("محدوده صفحات انتخاب‌شده معتبر نیست.");

            using var printDoc = new PrintDocument();
            printDoc.DocumentName = job.OriginalFileName;
            printDoc.PrinterSettings.PrinterName = job.PrinterSystemName;

            if (!printDoc.PrinterSettings.IsValid)
                throw new InvalidOperationException($"پرینتر «{job.PrinterSystemName}» روی سرور یافت نشد یا غیرفعال است.");

            printDoc.PrinterSettings.Copies = (short)Math.Clamp(job.Copies, 1, 999);
            printDoc.PrinterSettings.Collate = true;

            // Duplex
            if (printDoc.PrinterSettings.CanDuplex)
            {
                printDoc.PrinterSettings.Duplex = job.DuplexMode switch
                {
                    "LongEdge" => Duplex.Vertical,
                    "ShortEdge" => Duplex.Horizontal,
                    _ => Duplex.Simplex
                };
            }

            // Color / Grayscale
            printDoc.DefaultPageSettings.Color = job.ColorMode != "Grayscale" && printDoc.PrinterSettings.SupportsColor;

            // Paper Size
            var matchedPaper = FindPaperSize(printDoc.PrinterSettings, job.PaperSize);
            if (matchedPaper is not null)
                printDoc.DefaultPageSettings.PaperSize = matchedPaper;

            // Remove default huge margins so the PDF margins themselves are preserved
            printDoc.DefaultPageSettings.Margins = new Margins(0, 0, 0, 0);
            printDoc.OriginAtMargins = false;

            var currentIdx = 0;
            var dpi = Math.Clamp(_options.RenderDpi, 150, 600);

            printDoc.QueryPageSettings += (_, e) =>
            {
                ct.ThrowIfCancellationRequested();
                var pageIndex = pagesToPrint[currentIdx];

                if (job.Orientation == "Landscape")
                {
                    e.PageSettings.Landscape = true;
                }
                else if (job.Orientation == "Portrait")
                {
                    e.PageSettings.Landscape = false;
                }
                else // Auto
                {
                    using var ms = new MemoryStream(pdfBytes);
                    var size = Conversion.GetPageSize(ms, page: pageIndex);
                    e.PageSettings.Landscape = size.Width > size.Height;
                }
            };

            printDoc.PrintPage += (_, e) =>
            {
                ct.ThrowIfCancellationRequested();
                var pageIndex = pagesToPrint[currentIdx];

                using var ms = new MemoryStream(pdfBytes);
                using var skBitmap = Conversion.ToImage(ms, page: pageIndex, options: new RenderOptions(Dpi: dpi));
                using var skImage = SKImage.FromBitmap(skBitmap);
                using var pngData = skImage.Encode(SKEncodedImageFormat.Png, 100);
                using var bmpStream = new MemoryStream(pngData.ToArray());
                using var bitmap = new Bitmap(bmpStream);

                if (job.FlipMode == "Horizontal")
                    bitmap.RotateFlip(RotateFlipType.RotateNoneFlipX);
                else if (job.FlipMode == "Vertical")
                    bitmap.RotateFlip(RotateFlipType.RotateNoneFlipY);
                else if (job.FlipMode == "Both")
                    bitmap.RotateFlip(RotateFlipType.RotateNoneFlipXY);

                var targetRect = e.PageBounds;
                if (e.Graphics is not null)
                {
                    e.Graphics.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.HighQuality;
                    e.Graphics.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;

                    if (job.ScaleMode == "Actual")
                    {
                        var widthInHundredths = (int)Math.Round(bitmap.Width * 100.0 / dpi);
                        var heightInHundredths = (int)Math.Round(bitmap.Height * 100.0 / dpi);
                        e.Graphics.DrawImage(bitmap, new Rectangle(0, 0, widthInHundredths, heightInHundredths));
                    }
                    else // Fit
                    {
                        var fitted = ComputeFitRect(bitmap.Width, bitmap.Height, targetRect);
                        e.Graphics.DrawImage(bitmap, fitted);
                    }
                }

                currentIdx++;
                e.HasMorePages = currentIdx < pagesToPrint.Count;
            };

            // Use StandardPrintController so Windows never shows a modal "Printing..." dialog on the server
            printDoc.PrintController = new StandardPrintController();
            printDoc.Print();
        }, ct);
    }

    public async Task PrintTestPageAsync(RegisteredPrinter printer, CancellationToken ct = default)
    {
        var tempPdf = Path.Combine(Path.GetTempPath(), $"print_test_{Guid.NewGuid():N}.pdf");
        try
        {
            Document.Create(container =>
            {
                container.Page(page =>
                {
                    page.Size(PageSizes.A4);
                    page.Margin(20, Unit.Millimetre);
                    page.PageColor(Colors.White);
                    page.ContentFromRightToLeft();
                    page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(12));

                    page.Content().Column(col =>
                    {
                        col.Spacing(12);
                        col.Item().Text("صفحه آزمایشی چاپ‌یار (سرور پرینتر)").FontSize(22).Bold();
                        col.Item().LineHorizontal(1).LineColor(Colors.Grey.Medium);
                        col.Item().Text($"نام نمایشی پرینتر: {printer.DisplayName}");
                        col.Item().Text($"نام سیستمی پرینتر: {printer.SystemName}");
                        col.Item().Text($"نام سرور: {Environment.MachineName}");
                        col.Item().Text($"زمان چاپ: {DateTime.Now:yyyy/MM/dd HH:mm:ss}");
                        col.Item().PaddingTop(10).Text("اگر این صفحه به درستی چاپ شده است، ارتباط سرور پرینتر با دستگاه برقرار است.");
                    });
                });
            }).GeneratePdf(tempPdf);

            var testJob = new PrintJob
            {
                PrinterId = printer.Id,
                PrinterSystemName = printer.SystemName,
                PrinterDisplayName = printer.DisplayName,
                OriginalFileName = "TestPage.pdf",
                PdfFilePath = tempPdf,
                Copies = 1,
                PaperSize = printer.DefaultPaperSize,
                Orientation = "Portrait",
                ColorMode = "Grayscale",
                DuplexMode = "Simplex",
                ScaleMode = "Fit"
            };

            await PrintPdfAsync(testJob, ct);
        }
        finally
        {
            if (File.Exists(tempPdf))
                File.Delete(tempPdf);
        }
    }

    public static List<int> ParsePageRange(string? range, int totalPages)
    {
        if (string.IsNullOrWhiteSpace(range))
            return Enumerable.Range(0, totalPages).ToList();

        var pages = new SortedSet<int>();
        var parts = range.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

        foreach (var part in parts)
        {
            if (part.Contains('-'))
            {
                var bounds = part.Split('-', StringSplitOptions.TrimEntries);
                if (bounds.Length == 2 &&
                    int.TryParse(bounds[0], out var start) &&
                    int.TryParse(bounds[1], out var end))
                {
                    if (start > end) (start, end) = (end, start);
                    for (var p = Math.Max(1, start); p <= Math.Min(totalPages, end); p++)
                        pages.Add(p - 1);
                }
            }
            else if (int.TryParse(part, out var single) && single >= 1 && single <= totalPages)
            {
                pages.Add(single - 1);
            }
        }

        return pages.ToList();
    }

    private static PaperSize? FindPaperSize(PrinterSettings settings, string requested)
    {
        foreach (PaperSize ps in settings.PaperSizes)
        {
            if (ps.PaperName.Equals(requested, StringComparison.OrdinalIgnoreCase) ||
                ps.Kind.ToString().Equals(requested, StringComparison.OrdinalIgnoreCase))
            {
                return ps;
            }
        }
        foreach (PaperSize ps in settings.PaperSizes)
        {
            if (ps.PaperName.Contains(requested, StringComparison.OrdinalIgnoreCase))
                return ps;
        }
        return null;
    }

    private static Rectangle ComputeFitRect(int imgW, int imgH, Rectangle bounds)
    {
        var ratioX = (double)bounds.Width / imgW;
        var ratioY = (double)bounds.Height / imgH;
        var ratio = Math.Min(ratioX, ratioY);

        var newW = (int)Math.Round(imgW * ratio);
        var newH = (int)Math.Round(imgH * ratio);
        var posX = bounds.X + (bounds.Width - newW) / 2;
        var posY = bounds.Y + (bounds.Height - newH) / 2;

        return new Rectangle(posX, posY, newW, newH);
    }

    private record WmiPrinterInfo(string DriverName, string PortName, string StatusText, bool IsOffline);

    private Dictionary<string, WmiPrinterInfo> QueryWmiPrinters()
    {
        var map = new Dictionary<string, WmiPrinterInfo>(StringComparer.OrdinalIgnoreCase);
        try
        {
            using var searcher = new ManagementObjectSearcher("SELECT Name, DriverName, PortName, WorkOffline, PrinterStatus FROM Win32_Printer");
            foreach (var obj in searcher.Get())
            {
                var name = obj["Name"]?.ToString();
                if (string.IsNullOrWhiteSpace(name)) continue;

                var driver = obj["DriverName"]?.ToString() ?? "-";
                var port = obj["PortName"]?.ToString() ?? "-";
                var offline = obj["WorkOffline"] is bool b && b;
                var statusCode = obj["PrinterStatus"] is ushort s ? s : (ushort)3;

                var statusText = offline ? "آفلاین" : statusCode switch
                {
                    1 => "سایر",
                    2 => "نامشخص",
                    3 => "آماده",
                    4 => "در حال چاپ",
                    5 => "در حال گرم شدن",
                    6 => "متوقف شده",
                    7 => "آفلاین",
                    _ => "آماده"
                };

                map[name] = new WmiPrinterInfo(driver, port, statusText, offline || statusCode == 7);
            }
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "WMI Win32_Printer query failed; falling back to PrinterSettings only.");
        }

        return map;
    }
}
