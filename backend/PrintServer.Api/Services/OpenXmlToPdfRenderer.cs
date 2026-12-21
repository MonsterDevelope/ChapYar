using System.Text;
using DocumentFormat.OpenXml.Drawing;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Presentation;
using DocumentFormat.OpenXml.Spreadsheet;
using DocumentFormat.OpenXml.Wordprocessing;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
using SkiaSharp;

using Document = QuestPDF.Fluent.Document;
using Colors = QuestPDF.Helpers.Colors;

using WpParagraph = DocumentFormat.OpenXml.Wordprocessing.Paragraph;
using WpTable = DocumentFormat.OpenXml.Wordprocessing.Table;
using WpTableRow = DocumentFormat.OpenXml.Wordprocessing.TableRow;
using WpTableCell = DocumentFormat.OpenXml.Wordprocessing.TableCell;
using WpRun = DocumentFormat.OpenXml.Wordprocessing.Run;
using WpText = DocumentFormat.OpenXml.Wordprocessing.Text;
using WpBreak = DocumentFormat.OpenXml.Wordprocessing.Break;
using DrawingBlip = DocumentFormat.OpenXml.Drawing.Blip;

namespace PrintServer.Api.Services;

public class OpenXmlToPdfRenderer
{
    public bool CanHandleExtension(string ext) => ext.ToLowerInvariant() is ".docx" or ".xlsx" or ".pptx";

    public void ConvertToPdf(string inputPath, string outputPdfPath)
    {
        var ext = System.IO.Path.GetExtension(inputPath).ToLowerInvariant();
        switch (ext)
        {
            case ".docx":
                ConvertDocxToPdf(inputPath, outputPdfPath);
                break;
            case ".xlsx":
                ConvertXlsxToPdf(inputPath, outputPdfPath);
                break;
            case ".pptx":
                ConvertPptxToPdf(inputPath, outputPdfPath);
                break;
            default:
                throw new NotSupportedException($"تبدیل داخلی OpenXML برای فرمت {ext} پشتیبانی نمی‌شود (برای فرمت‌های قدیمی doc/xls/ppt نصب LibreOffice لازم است).");
        }
    }

    private void ConvertDocxToPdf(string inputPath, string outputPdfPath)
    {
        using var wordDoc = WordprocessingDocument.Open(inputPath, false);
        var body = wordDoc.MainDocumentPart?.Document?.Body
            ?? throw new InvalidOperationException("محتوای سند Word قابل خواندن نیست.");

        var fullText = body.InnerText ?? string.Empty;
        var isRtl = ContainsPersianOrArabic(fullText);

        // Pre-extract blocks (paragraphs, tables, images) so QuestPDF renders cleanly without keeping OpenXML open
        var blocks = new List<DocBlock>();

        foreach (var child in body.ChildElements)
        {
            if (child is WpParagraph p)
            {
                // Extract any embedded images inside the paragraph
                foreach (var blip in p.Descendants<DrawingBlip>())
                {
                    var embedId = blip.Embed?.Value;
                    if (!string.IsNullOrEmpty(embedId) &&
                        wordDoc.MainDocumentPart?.GetPartById(embedId) is ImagePart imgPart)
                    {
                        var pngBytes = NormalizeImageToPng(imgPart);
                        if (pngBytes is not null)
                            blocks.Add(new ImageBlock(pngBytes));
                    }
                }

                var styleId = p.ParagraphProperties?.ParagraphStyleId?.Val?.Value ?? string.Empty;
                var isHeading = styleId.StartsWith("Heading", StringComparison.OrdinalIgnoreCase) ||
                                styleId.StartsWith("Title", StringComparison.OrdinalIgnoreCase);

                var runs = new List<TextSpanInfo>();
                foreach (var run in p.Elements<WpRun>())
                {
                    var bold = isHeading || run.RunProperties?.Bold is not null;
                    var italic = run.RunProperties?.Italic is not null;
                    var sb = new StringBuilder();
                    foreach (var rChild in run.ChildElements)
                    {
                        if (rChild is WpText t) sb.Append(t.Text);
                        else if (rChild is WpBreak) sb.Append('\n');
                        else if (rChild is TabChar) sb.Append("    ");
                    }
                    if (sb.Length > 0)
                        runs.Add(new TextSpanInfo(sb.ToString(), bold, italic));
                }

                if (runs.Count > 0)
                {
                    var fontSize = styleId.Equals("Title", StringComparison.OrdinalIgnoreCase) ? 18f
                        : styleId.Equals("Heading1", StringComparison.OrdinalIgnoreCase) ? 16f
                        : styleId.Equals("Heading2", StringComparison.OrdinalIgnoreCase) ? 14f
                        : isHeading ? 12.5f : 11f;
                    blocks.Add(new ParagraphBlock(runs, fontSize, isHeading));
                }
            }
            else if (child is WpTable tbl)
            {
                var rows = new List<List<string>>();
                foreach (var tr in tbl.Elements<WpTableRow>())
                {
                    var cells = tr.Elements<WpTableCell>().Select(c => c.InnerText.Trim()).ToList();
                    if (cells.Count > 0) rows.Add(cells);
                }
                if (rows.Count > 0)
                    blocks.Add(new TableBlock(rows));
            }
        }

        if (blocks.Count == 0)
            blocks.Add(new ParagraphBlock([new TextSpanInfo("(سند خالی است)", false, false)], 11f, false));

        Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(PageSizes.A4);
                page.Margin(18, Unit.Millimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(11).LineHeight(1.55f));

                if (isRtl)
                    page.ContentFromRightToLeft();

                page.Content().Column(col =>
                {
                    col.Spacing(6);
                    foreach (var block in blocks)
                    {
                        switch (block)
                        {
                            case ParagraphBlock pb:
                                col.Item().PaddingTop(pb.IsHeading ? 6 : 0).Text(txt =>
                                {
                                    foreach (var span in pb.Spans)
                                    {
                                        var s = txt.Span(span.Text).FontSize(pb.FontSize);
                                        if (span.Bold) s.Bold();
                                        if (span.Italic) s.Italic();
                                    }
                                });
                                break;

                            case ImageBlock ib:
                                col.Item().AlignCenter().MaxHeight(340).Image(ib.PngBytes).FitArea();
                                break;

                            case TableBlock tb:
                                var colCount = tb.Rows.Max(r => r.Count);
                                if (colCount > 0)
                                {
                                    col.Item().PaddingVertical(4).Table(table =>
                                    {
                                        table.ColumnsDefinition(cols =>
                                        {
                                            for (var i = 0; i < colCount; i++)
                                                cols.RelativeColumn();
                                        });

                                        for (var rIdx = 0; rIdx < tb.Rows.Count; rIdx++)
                                        {
                                            var row = tb.Rows[rIdx];
                                            for (var cIdx = 0; cIdx < colCount; cIdx++)
                                            {
                                                var val = cIdx < row.Count ? row[cIdx] : string.Empty;
                                                var cell = table.Cell()
                                                    .Border(0.5f)
                                                    .BorderColor(Colors.Grey.Medium)
                                                    .Background(rIdx == 0 ? Colors.Grey.Lighten3 : Colors.White)
                                                    .Padding(5);
                                                if (rIdx == 0)
                                                    cell.Text(val).FontSize(10).Bold();
                                                else
                                                    cell.Text(val).FontSize(10);
                                            }
                                        }
                                    });
                                }
                                break;
                        }
                    }
                });

                page.Footer().AlignCenter().Text(x =>
                {
                    x.Span("صفحه ").FontSize(9);
                    x.CurrentPageNumber().FontSize(9);
                    x.Span(" از ").FontSize(9);
                    x.TotalPages().FontSize(9);
                });
            });
        }).GeneratePdf(outputPdfPath);
    }

    private void ConvertXlsxToPdf(string inputPath, string outputPdfPath)
    {
        using var spreadDoc = SpreadsheetDocument.Open(inputPath, false);
        var wbPart = spreadDoc.WorkbookPart
            ?? throw new InvalidOperationException("فایل Excel قابل خواندن نیست.");

        var sharedStrings = wbPart.SharedStringTablePart?.SharedStringTable?
            .Elements<SharedStringItem>()
            .Select(s => s.InnerText)
            .ToList() ?? [];

        var sheetsData = new List<(string Name, List<List<string>> Rows, int MaxCols, bool IsRtl)>();

        foreach (var sheet in wbPart.Workbook?.Descendants<Sheet>() ?? [])
        {
            var relId = sheet.Id?.Value;
            if (string.IsNullOrEmpty(relId)) continue;
            if (wbPart.GetPartById(relId) is not WorksheetPart wsPart) continue;

            var rows = new List<List<string>>();
            var maxCols = 0;
            var allText = new StringBuilder();

            foreach (var row in wsPart.Worksheet?.Descendants<Row>() ?? [])
            {
                var rowValues = new List<string>();
                var currentCol = 0;

                foreach (var cell in row.Elements<Cell>())
                {
                    var colIdx = GetColumnIndex(cell.CellReference?.Value);
                    if (colIdx >= 0)
                    {
                        while (currentCol < colIdx)
                        {
                            rowValues.Add(string.Empty);
                            currentCol++;
                        }
                    }

                    var val = ReadCellValue(cell, sharedStrings);
                    rowValues.Add(val);
                    allText.Append(val);
                    currentCol++;
                }

                if (rowValues.Any(v => !string.IsNullOrWhiteSpace(v)))
                {
                    if (rowValues.Count > maxCols) maxCols = rowValues.Count;
                    rows.Add(rowValues);
                }
            }

            if (rows.Count > 0)
            {
                sheetsData.Add((
                    sheet.Name?.Value ?? "Sheet",
                    rows,
                    Math.Min(maxCols, 18),
                    ContainsPersianOrArabic(allText.ToString())
                ));
            }
        }

        if (sheetsData.Count == 0)
            throw new InvalidOperationException("هیچ داده‌ای در فایل Excel یافت نشد.");

        Document.Create(container =>
        {
            foreach (var sheet in sheetsData)
            {
                var landscape = sheet.MaxCols > 5;
                container.Page(page =>
                {
                    page.Size(landscape ? PageSizes.A4.Landscape() : PageSizes.A4.Portrait());
                    page.Margin(12, Unit.Millimetre);
                    page.PageColor(Colors.White);
                    page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(9));

                    if (sheet.IsRtl)
                        page.ContentFromRightToLeft();

                    page.Header().PaddingBottom(6).Text(sheet.Name).FontSize(13).Bold();

                    page.Content().Table(table =>
                    {
                        table.ColumnsDefinition(cols =>
                        {
                            for (var i = 0; i < sheet.MaxCols; i++)
                                cols.RelativeColumn();
                        });

                        for (var rIdx = 0; rIdx < sheet.Rows.Count; rIdx++)
                        {
                            var row = sheet.Rows[rIdx];
                            for (var cIdx = 0; cIdx < sheet.MaxCols; cIdx++)
                            {
                                var val = cIdx < row.Count ? row[cIdx] : string.Empty;
                                var cell = table.Cell()
                                    .Border(0.5f)
                                    .BorderColor(Colors.Grey.Medium)
                                    .Background(rIdx == 0 ? Colors.Grey.Lighten3 : Colors.White)
                                    .Padding(4);
                                if (rIdx == 0)
                                    cell.Text(val).Bold();
                                else
                                    cell.Text(val);
                            }
                        }
                    });

                    page.Footer().AlignCenter().Text(x =>
                    {
                        x.Span("صفحه ").FontSize(8);
                        x.CurrentPageNumber().FontSize(8);
                        x.Span(" از ").FontSize(8);
                        x.TotalPages().FontSize(8);
                    });
                });
            }
        }).GeneratePdf(outputPdfPath);
    }

    private void ConvertPptxToPdf(string inputPath, string outputPdfPath)
    {
        using var presDoc = PresentationDocument.Open(inputPath, false);
        var presPart = presDoc.PresentationPart
            ?? throw new InvalidOperationException("فایل PowerPoint قابل خواندن نیست.");

        var slideIds = presPart.Presentation?.SlideIdList?.Elements<SlideId>().ToList() ?? [];
        var slides = new List<(List<string> Lines, List<byte[]> Images, bool IsRtl)>();

        foreach (var sId in slideIds)
        {
            var relId = sId.RelationshipId?.Value;
            if (string.IsNullOrEmpty(relId)) continue;
            if (presPart.GetPartById(relId) is not SlidePart slidePart) continue;

            var lines = new List<string>();
            foreach (var p in slidePart.Slide?.Descendants<DocumentFormat.OpenXml.Drawing.Paragraph>() ?? [])
            {
                var line = p.InnerText.Trim();
                if (!string.IsNullOrWhiteSpace(line))
                    lines.Add(line);
            }

            var images = new List<byte[]>();
            foreach (var imgPart in slidePart.ImageParts)
            {
                var png = NormalizeImageToPng(imgPart);
                if (png is not null) images.Add(png);
            }

            var isRtl = ContainsPersianOrArabic(string.Join(' ', lines));
            slides.Add((lines, images, isRtl));
        }

        if (slides.Count == 0)
            throw new InvalidOperationException("هیچ اسلایدی در فایل PowerPoint یافت نشد.");

        Document.Create(container =>
        {
            for (var idx = 0; idx < slides.Count; idx++)
            {
                var slide = slides[idx];
                var slideNumber = idx + 1;

                container.Page(page =>
                {
                    page.Size(PageSizes.A4.Landscape());
                    page.Margin(18, Unit.Millimetre);
                    page.PageColor(Colors.White);
                    page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(13).LineHeight(1.5f));

                    if (slide.IsRtl)
                        page.ContentFromRightToLeft();

                    page.Content().Border(1).BorderColor(Colors.Grey.Lighten2).Padding(20).Column(col =>
                    {
                        col.Spacing(10);
                        for (var i = 0; i < slide.Lines.Count; i++)
                        {
                            var txt = col.Item().Text(slide.Lines[i]);
                            if (i == 0) txt.FontSize(20).Bold();
                        }

                        foreach (var img in slide.Images.Take(2))
                        {
                            col.Item().AlignCenter().MaxHeight(240).Image(img).FitArea();
                        }
                    });

                    page.Footer().AlignCenter().Text($"اسلاید {slideNumber} از {slides.Count}").FontSize(9);
                });
            }
        }).GeneratePdf(outputPdfPath);
    }

    private static byte[]? NormalizeImageToPng(ImagePart part)
    {
        try
        {
            using var stream = part.GetStream();
            using var bitmap = SKBitmap.Decode(stream);
            if (bitmap is null) return null;
            using var img = SKImage.FromBitmap(bitmap);
            using var data = img.Encode(SKEncodedImageFormat.Png, 95);
            return data.ToArray();
        }
        catch
        {
            return null;
        }
    }

    private static string ReadCellValue(Cell cell, List<string> sharedStrings)
    {
        var raw = cell.CellValue?.Text ?? cell.InnerText ?? string.Empty;
        if (cell.DataType?.Value == CellValues.SharedString &&
            int.TryParse(raw, out var idx) &&
            idx >= 0 && idx < sharedStrings.Count)
        {
            return sharedStrings[idx];
        }
        return raw;
    }

    private static int GetColumnIndex(string? cellRef)
    {
        if (string.IsNullOrWhiteSpace(cellRef)) return -1;
        var col = 0;
        foreach (var ch in cellRef)
        {
            if (char.IsLetter(ch))
                col = col * 26 + (char.ToUpperInvariant(ch) - 'A' + 1);
            else
                break;
        }
        return col - 1;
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

    private abstract record DocBlock;
    private record TextSpanInfo(string Text, bool Bold, bool Italic);
    private record ParagraphBlock(List<TextSpanInfo> Spans, float FontSize, bool IsHeading) : DocBlock;
    private record ImageBlock(byte[] PngBytes) : DocBlock;
    private record TableBlock(List<List<string>> Rows) : DocBlock;
}
