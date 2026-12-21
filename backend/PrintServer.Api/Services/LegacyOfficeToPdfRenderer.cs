using System.Buffers.Binary;
using System.Text;
using NPOI.HSSF.UserModel;
using NPOI.POIFS.FileSystem;
using NPOI.SS.UserModel;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;

using Document = QuestPDF.Fluent.Document;
using Colors = QuestPDF.Helpers.Colors;

namespace PrintServer.Api.Services;

public class LegacyOfficeToPdfRenderer
{
    public bool CanHandleExtension(string ext) => ext.ToLowerInvariant() is ".xls" or ".doc" or ".ppt" or ".rtf";

    public void ConvertToPdf(string inputPath, string outputPdfPath)
    {
        var ext = Path.GetExtension(inputPath).ToLowerInvariant();
        switch (ext)
        {
            case ".xls":
                ConvertXlsToPdf(inputPath, outputPdfPath);
                break;
            case ".doc":
                ConvertDocToPdf(inputPath, outputPdfPath);
                break;
            case ".ppt":
                ConvertPptToPdf(inputPath, outputPdfPath);
                break;
            case ".rtf":
                ConvertRtfToPdf(inputPath, outputPdfPath);
                break;
            default:
                throw new NotSupportedException($"فرمت {ext} پشتیبانی نمی‌شود.");
        }
    }

    private void ConvertXlsToPdf(string inputPath, string outputPdfPath)
    {
        using var fs = File.OpenRead(inputPath);
        using var workbook = new HSSFWorkbook(fs);
        var formatter = new DataFormatter();

        var sheetsData = new List<(string Name, List<List<string>> Rows, int MaxCols, bool IsRtl)>();

        for (var s = 0; s < workbook.NumberOfSheets; s++)
        {
            var sheet = workbook.GetSheetAt(s);
            if (sheet is null) continue;

            var rows = new List<List<string>>();
            var maxCols = 0;
            var allText = new StringBuilder();

            for (var r = sheet.FirstRowNum; r <= sheet.LastRowNum; r++)
            {
                var row = sheet.GetRow(r);
                if (row is null) continue;

                var lastCell = Math.Min((int)row.LastCellNum, 18);
                if (lastCell <= 0) continue;

                var vals = new List<string>(lastCell);
                for (var c = 0; c < lastCell; c++)
                {
                    var cell = row.GetCell(c);
                    var v = cell is null ? string.Empty : formatter.FormatCellValue(cell);
                    vals.Add(v);
                    allText.Append(v);
                }

                if (vals.Any(x => !string.IsNullOrWhiteSpace(x)))
                {
                    if (vals.Count > maxCols) maxCols = vals.Count;
                    rows.Add(vals);
                }
            }

            if (rows.Count > 0)
            {
                sheetsData.Add((
                    sheet.SheetName ?? $"Sheet {s + 1}",
                    rows,
                    Math.Min(maxCols, 18),
                    ContainsPersianOrArabic(allText.ToString())
                ));
            }
        }

        if (sheetsData.Count == 0)
            throw new InvalidOperationException("هیچ داده‌ای در فایل Excel قدیمی (.xls) یافت نشد.");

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

    private void ConvertDocToPdf(string inputPath, string outputPdfPath)
    {
        var extracted = ExtractLegacyDocText(inputPath);
        if (string.IsNullOrWhiteSpace(extracted))
            throw new InvalidOperationException("متنی در فایل Word قدیمی (.doc) قابل استخراج نبود.");

        RenderPlainParagraphsToPdf(extracted, outputPdfPath);
    }

    private void ConvertPptToPdf(string inputPath, string outputPdfPath)
    {
        var slides = ExtractLegacyPptSlides(inputPath);
        if (slides.Count == 0)
            throw new InvalidOperationException("محتوایی در فایل PowerPoint قدیمی (.ppt) یافت نشد.");

        Document.Create(container =>
        {
            for (var idx = 0; idx < slides.Count; idx++)
            {
                var lines = slides[idx];
                var slideNum = idx + 1;
                var isRtl = ContainsPersianOrArabic(string.Join(' ', lines));

                container.Page(page =>
                {
                    page.Size(PageSizes.A4.Landscape());
                    page.Margin(18, Unit.Millimetre);
                    page.PageColor(Colors.White);
                    page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(13).LineHeight(1.5f));

                    if (isRtl)
                        page.ContentFromRightToLeft();

                    page.Content().Border(1).BorderColor(Colors.Grey.Lighten2).Padding(20).Column(col =>
                    {
                        col.Spacing(10);
                        for (var i = 0; i < lines.Count; i++)
                        {
                            var t = col.Item().Text(lines[i]);
                            if (i == 0) t.FontSize(20).Bold();
                        }
                    });

                    page.Footer().AlignCenter().Text($"اسلاید {slideNum} از {slides.Count}").FontSize(9);
                });
            }
        }).GeneratePdf(outputPdfPath);
    }

    private void ConvertRtfToPdf(string inputPath, string outputPdfPath)
    {
        var raw = File.ReadAllText(inputPath, Encoding.Latin1);
        var text = ParseRtfToPlainText(raw);
        if (string.IsNullOrWhiteSpace(text))
            throw new InvalidOperationException("فایل RTF خالی یا غیرقابل خواندن است.");

        RenderPlainParagraphsToPdf(text, outputPdfPath);
    }

    private static void RenderPlainParagraphsToPdf(string text, string outputPdfPath)
    {
        var isRtl = ContainsPersianOrArabic(text);
        var paragraphs = text
            .Replace("\r\n", "\n")
            .Replace("\r", "\n")
            .Split('\n', StringSplitOptions.None);

        Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(PageSizes.A4);
                page.Margin(18, Unit.Millimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontFamily("Tahoma").FontSize(11).LineHeight(1.6f));

                if (isRtl)
                    page.ContentFromRightToLeft();

                page.Content().Column(col =>
                {
                    col.Spacing(5);
                    foreach (var p in paragraphs)
                    {
                        if (!string.IsNullOrWhiteSpace(p))
                            col.Item().Text(p.TrimEnd());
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

    /// <summary>
    /// Reads OLE2 Word 97-2003 (.doc) using NPOI POIFSFileSystem and parses the FIB + CLX Piece Table.
    /// </summary>
    private static string ExtractLegacyDocText(string path)
    {
        using var fs = File.OpenRead(path);
        var poifs = new POIFSFileSystem(fs);
        var root = poifs.Root;

        if (!root.HasEntry("WordDocument"))
            throw new InvalidOperationException("ساختار فایل Word قدیمی (.doc) معتبر نیست.");

        var wordBytes = ReadOleEntry(root, "WordDocument");
        if (wordBytes.Length < 0x200)
            throw new InvalidOperationException("فایل Word قدیمی ناقص است.");

        var flags = BinaryPrimitives.ReadUInt16LittleEndian(wordBytes.AsSpan(0x000A, 2));
        var useTable1 = (flags & 0x0200) != 0;
        var tableName = useTable1 ? "1Table" : "0Table";

        if (root.HasEntry(tableName))
        {
            var tableBytes = ReadOleEntry(root, tableName);
            var fcClx = BinaryPrimitives.ReadUInt32LittleEndian(wordBytes.AsSpan(0x01A2, 4));
            var lcbClx = BinaryPrimitives.ReadUInt32LittleEndian(wordBytes.AsSpan(0x01A6, 4));

            if (fcClx < tableBytes.Length && lcbClx > 0 && fcClx + lcbClx <= tableBytes.Length)
            {
                var clx = tableBytes.AsSpan((int)fcClx, (int)lcbClx);
                var parsed = ParseWordClxPieceTable(wordBytes, clx);
                if (!string.IsNullOrWhiteSpace(parsed))
                    return CleanWordControlChars(parsed);
            }
        }

        // Fallback: extract readable UTF-16LE text directly from WordDocument stream
        var fallback = Encoding.Unicode.GetString(wordBytes);
        return CleanWordControlChars(fallback);
    }

    private static string ParseWordClxPieceTable(byte[] wordBytes, ReadOnlySpan<byte> clx)
    {
        var pos = 0;
        // Skip Prc records (clxt == 0x01)
        while (pos < clx.Length && clx[pos] == 0x01)
        {
            if (pos + 3 > clx.Length) return string.Empty;
            var cbGrpprl = BinaryPrimitives.ReadUInt16LittleEndian(clx.Slice(pos + 1, 2));
            pos += 3 + cbGrpprl;
        }

        // Expect Pcdt (clxt == 0x02)
        if (pos + 5 > clx.Length || clx[pos] != 0x02)
            return string.Empty;

        var lcb = BinaryPrimitives.ReadInt32LittleEndian(clx.Slice(pos + 1, 4));
        pos += 5;
        if (lcb <= 4 || pos + lcb > clx.Length)
            return string.Empty;

        var plcPcd = clx.Slice(pos, lcb);
        var n = (lcb - 4) / 12; // (n+1)*4 CPs + n*8 PCDs
        if (n <= 0) return string.Empty;

        var sb = new StringBuilder();
        var cpSectionLen = (n + 1) * 4;

        for (var i = 0; i < n; i++)
        {
            var cpStart = BinaryPrimitives.ReadInt32LittleEndian(plcPcd.Slice(i * 4, 4));
            var cpEnd = BinaryPrimitives.ReadInt32LittleEndian(plcPcd.Slice((i + 1) * 4, 4));
            var charCount = cpEnd - cpStart;
            if (charCount <= 0) continue;

            var pcdOffset = cpSectionLen + i * 8;
            if (pcdOffset + 6 > plcPcd.Length) break;

            var fcRaw = BinaryPrimitives.ReadUInt32LittleEndian(plcPcd.Slice(pcdOffset + 2, 4));
            var isCompressedAnsi = (fcRaw & 0x40000000) != 0;
            var fc = (int)(fcRaw & 0x3FFFFFFF);

            if (isCompressedAnsi)
            {
                var byteOffset = fc / 2;
                if (byteOffset >= 0 && byteOffset < wordBytes.Length)
                {
                    var len = Math.Min(charCount, wordBytes.Length - byteOffset);
                    sb.Append(Encoding.Latin1.GetString(wordBytes, byteOffset, len));
                }
            }
            else
            {
                var byteLen = charCount * 2;
                if (fc >= 0 && fc < wordBytes.Length)
                {
                    var len = Math.Min(byteLen, wordBytes.Length - fc);
                    len -= len % 2;
                    if (len > 0)
                        sb.Append(Encoding.Unicode.GetString(wordBytes, fc, len));
                }
            }
        }

        return sb.ToString();
    }

    private static string CleanWordControlChars(string raw)
    {
        var sb = new StringBuilder(raw.Length);
        foreach (var ch in raw)
        {
            if (ch == '\r' || ch == '\u000B' || ch == '\u000C') sb.Append('\n');
            else if (ch == '\t' || ch == '\u0007') sb.Append("   ");
            else if (ch >= 0x20 && ch != 0xFFFD && ch != 0xFEFF) sb.Append(ch);
        }
        return sb.ToString().Trim();
    }

    /// <summary>
    /// Reads OLE2 PowerPoint 97-2003 (.ppt) using NPOI POIFSFileSystem and extracts TextCharsAtom / TextBytesAtom records.
    /// </summary>
    private static List<List<string>> ExtractLegacyPptSlides(string path)
    {
        using var fs = File.OpenRead(path);
        var poifs = new POIFSFileSystem(fs);
        var root = poifs.Root;

        if (!root.HasEntry("PowerPoint Document"))
            throw new InvalidOperationException("ساختار فایل PowerPoint قدیمی (.ppt) معتبر نیست.");

        var data = ReadOleEntry(root, "PowerPoint Document");
        var slides = new List<List<string>>();
        var currentSlide = new List<string>();

        var pos = 0;
        while (pos + 8 <= data.Length)
        {
            var verAndInst = BinaryPrimitives.ReadUInt16LittleEndian(data.AsSpan(pos, 2));
            var recType = BinaryPrimitives.ReadUInt16LittleEndian(data.AsSpan(pos + 2, 2));
            var recLen = BinaryPrimitives.ReadUInt32LittleEndian(data.AsSpan(pos + 4, 4));
            var isContainer = (verAndInst & 0x000F) == 0x000F;

            pos += 8;

            if (recType == 0x03EE) // Slide container
            {
                if (currentSlide.Count > 0)
                {
                    slides.Add(currentSlide);
                    currentSlide = [];
                }
            }

            if (isContainer)
            {
                // Step into container children
                continue;
            }

            var len = (int)Math.Min(recLen, (uint)(data.Length - pos));
            if (len < 0) break;

            if (recType == 0x0FA0 && len >= 2) // TextCharsAtom (UTF-16LE)
            {
                var txt = Encoding.Unicode.GetString(data, pos, len - (len % 2)).Replace('\r', '\n').Trim();
                if (!string.IsNullOrWhiteSpace(txt))
                    currentSlide.Add(txt);
            }
            else if (recType == 0x0FA8 && len >= 1) // TextBytesAtom (Latin1)
            {
                var txt = Encoding.Latin1.GetString(data, pos, len).Replace('\r', '\n').Trim();
                if (!string.IsNullOrWhiteSpace(txt))
                    currentSlide.Add(txt);
            }

            pos += len;
        }

        if (currentSlide.Count > 0)
            slides.Add(currentSlide);

        return slides;
    }

    private static byte[] ReadOleEntry(DirectoryNode root, string entryName)
    {
        var entry = (DocumentEntry)root.GetEntry(entryName);
        using var docStream = new DocumentInputStream(entry);
        var buffer = new byte[entry.Size];
        var read = 0;
        while (read < buffer.Length)
        {
            var n = docStream.Read(buffer, read, buffer.Length - read);
            if (n <= 0) break;
            read += n;
        }
        return buffer;
    }

    private static string ParseRtfToPlainText(string rtf)
    {
        var sb = new StringBuilder();
        var skipGroupDepth = -1;
        var depth = 0;
        var i = 0;

        while (i < rtf.Length)
        {
            var ch = rtf[i];
            if (ch == '{')
            {
                depth++;
                i++;
                // Skip non-body metadata groups
                if (skipGroupDepth < 0 && i < rtf.Length)
                {
                    var ahead = rtf.AsSpan(i, Math.Min(20, rtf.Length - i));
                    if (ahead.StartsWith(@"\fonttbl") || ahead.StartsWith(@"\colortbl") ||
                        ahead.StartsWith(@"\stylesheet") || ahead.StartsWith(@"\info") ||
                        ahead.StartsWith(@"\pict") || ahead.StartsWith(@"\*"))
                    {
                        skipGroupDepth = depth;
                    }
                }
                continue;
            }
            if (ch == '}')
            {
                if (depth == skipGroupDepth) skipGroupDepth = -1;
                depth = Math.Max(0, depth - 1);
                i++;
                continue;
            }

            if (skipGroupDepth >= 0)
            {
                i++;
                continue;
            }

            if (ch == '\\')
            {
                i++;
                if (i >= rtf.Length) break;
                var next = rtf[i];

                if (next is '\\' or '{' or '}')
                {
                    sb.Append(next);
                    i++;
                }
                else if (next == '\'')
                {
                    if (i + 2 < rtf.Length && byte.TryParse(rtf.AsSpan(i + 1, 2), System.Globalization.NumberStyles.HexNumber, null, out var b))
                    {
                        sb.Append((char)b);
                        i += 3;
                    }
                    else i++;
                }
                else if (char.IsLetter(next))
                {
                    var start = i;
                    while (i < rtf.Length && char.IsLetter(rtf[i])) i++;
                    var word = rtf[start..i];

                    var numStart = i;
                    if (i < rtf.Length && (rtf[i] == '-' || char.IsDigit(rtf[i])))
                    {
                        i++;
                        while (i < rtf.Length && char.IsDigit(rtf[i])) i++;
                    }
                    var paramStr = rtf[numStart..i];
                    if (i < rtf.Length && rtf[i] == ' ') i++;

                    if (word is "par" or "line") sb.Append('\n');
                    else if (word == "tab") sb.Append("    ");
                    else if (word == "u" && int.TryParse(paramStr, out var code))
                    {
                        if (code < 0) code += 65536;
                        sb.Append((char)code);
                        // Skip replacement fallback char after \uN
                        if (i < rtf.Length && rtf[i] == '?') i++;
                    }
                }
                else
                {
                    i++;
                }
                continue;
            }

            if (ch != '\r' && ch != '\n')
                sb.Append(ch);
            i++;
        }

        return sb.ToString().Trim();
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
}
