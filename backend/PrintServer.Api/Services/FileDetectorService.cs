namespace PrintServer.Api.Services;

public record DetectedFileInfo(
    string Category,      // PDF, Office, Image, Text, Unknown
    string Extension,     // normalized lowercase extension including dot
    string ContentType
);

public class FileDetectorService
{
    private static readonly HashSet<string> OfficeExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".docx", ".doc", ".xlsx", ".xls", ".pptx", ".ppt", ".odt", ".ods", ".odp", ".rtf"
    };

    private static readonly HashSet<string> ImageExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".jpg", ".jpeg", ".png", ".bmp", ".webp", ".gif", ".tif", ".tiff", ".heic", ".heif"
    };

    private static readonly HashSet<string> TextExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".txt", ".log", ".csv", ".md", ".json", ".xml", ".ini", ".yaml", ".yml"
    };

    private static readonly HashSet<string> CadExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".dwg", ".dxf"
    };

    public DetectedFileInfo Detect(string fileName, byte[] headerBytes, string? providedContentType = null)
    {
        var ext = Path.GetExtension(fileName)?.ToLowerInvariant() ?? string.Empty;

        // 1. Check Magic Bytes first for strong identification
        if (StartsWith(headerBytes, 0x25, 0x50, 0x44, 0x46)) // %PDF
            return new DetectedFileInfo("PDF", ".pdf", "application/pdf");

        if (StartsWith(headerBytes, 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)) // PNG
            return new DetectedFileInfo("Image", ".png", "image/png");

        if (StartsWith(headerBytes, 0xFF, 0xD8, 0xFF)) // JPEG
            return new DetectedFileInfo("Image", ".jpg", "image/jpeg");

        if (StartsWith(headerBytes, 0x47, 0x49, 0x46, 0x38)) // GIF8
            return new DetectedFileInfo("Image", ".gif", "image/gif");

        if (StartsWith(headerBytes, 0x42, 0x4D)) // BM (BMP)
            return new DetectedFileInfo("Image", ".bmp", "image/bmp");

        if (headerBytes.Length >= 12 &&
            StartsWith(headerBytes, 0x52, 0x49, 0x46, 0x46) && // RIFF
            headerBytes[8] == 0x57 && headerBytes[9] == 0x45 && headerBytes[10] == 0x42 && headerBytes[11] == 0x50) // WEBP
            return new DetectedFileInfo("Image", ".webp", "image/webp");

        if (StartsWith(headerBytes, 0x49, 0x49, 0x2A, 0x00) || StartsWith(headerBytes, 0x4D, 0x4D, 0x00, 0x2A)) // TIFF
            return new DetectedFileInfo("Image", ".tiff", "image/tiff");

        // Apple iPhone HEIC / HEIF (ISOBMFF box: ....ftypheic / ftypmif1 / ftypheix)
        if (headerBytes.Length >= 12 &&
            headerBytes[4] == 0x66 && headerBytes[5] == 0x74 && headerBytes[6] == 0x79 && headerBytes[7] == 0x70) // ftyp
        {
            var brand = System.Text.Encoding.ASCII.GetString(headerBytes, 8, 4).ToLowerInvariant();
            if (brand is "heic" or "heix" or "hevc" or "hevx" or "mif1" or "msf1" or "heif")
                return new DetectedFileInfo("Image", ".heic", "image/heic");
        }

        // AutoCAD DWG (AC10xx magic header)
        if (StartsWith(headerBytes, 0x41, 0x43, 0x31, 0x30)) // AC10
            return new DetectedFileInfo("CAD", ".dwg", "application/acad");

        // Legacy MS Office OLE2 Compound Document (.doc, .xls, .ppt)
        if (StartsWith(headerBytes, 0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1))
        {
            var officeExt = OfficeExtensions.Contains(ext) ? ext : ".doc";
            return new DetectedFileInfo("Office", officeExt, GetMimeType(officeExt));
        }

        // RTF
        if (StartsWith(headerBytes, 0x7B, 0x5C, 0x72, 0x74, 0x66)) // {\rtf
            return new DetectedFileInfo("Office", ".rtf", "application/rtf");

        // OOXML / OpenDocument (ZIP container with Office extension)
        if (StartsWith(headerBytes, 0x50, 0x4B, 0x03, 0x04) && OfficeExtensions.Contains(ext))
            return new DetectedFileInfo("Office", ext, GetMimeType(ext));

        // 2. Fallback to extension
        if (ext == ".pdf")
            return new DetectedFileInfo("PDF", ".pdf", "application/pdf");

        if (OfficeExtensions.Contains(ext))
            return new DetectedFileInfo("Office", ext, GetMimeType(ext));

        if (ImageExtensions.Contains(ext))
            return new DetectedFileInfo("Image", ext, GetMimeType(ext));

        if (CadExtensions.Contains(ext))
            return new DetectedFileInfo("CAD", ext, GetMimeType(ext));

        if (TextExtensions.Contains(ext))
            return new DetectedFileInfo("Text", ext, "text/plain; charset=utf-8");

        // 3. Heuristic check: is it plain UTF-8 text even without extension?
        if (LooksLikePlainText(headerBytes))
            return new DetectedFileInfo("Text", string.IsNullOrEmpty(ext) ? ".txt" : ext, "text/plain; charset=utf-8");

        return new DetectedFileInfo("Unknown", ext, providedContentType ?? "application/octet-stream");
    }

    private static bool StartsWith(byte[] data, params byte[] prefix)
    {
        if (data.Length < prefix.Length) return false;
        for (var i = 0; i < prefix.Length; i++)
        {
            if (data[i] != prefix[i]) return false;
        }
        return true;
    }

    private static bool LooksLikePlainText(byte[] data)
    {
        if (data.Length == 0) return true;
        var sampleLen = Math.Min(data.Length, 512);
        var controlCount = 0;
        for (var i = 0; i < sampleLen; i++)
        {
            var b = data[i];
            if (b == 0) return false; // NUL byte -> binary
            if (b < 0x20 && b != 0x09 && b != 0x0A && b != 0x0D)
                controlCount++;
        }
        return controlCount < sampleLen * 0.05;
    }

    private static string GetMimeType(string ext) => ext.ToLowerInvariant() switch
    {
        ".pdf" => "application/pdf",
        ".docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        ".doc" => "application/msword",
        ".xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        ".xls" => "application/vnd.ms-excel",
        ".pptx" => "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        ".ppt" => "application/vnd.ms-powerpoint",
        ".odt" => "application/vnd.oasis.opendocument.text",
        ".ods" => "application/vnd.oasis.opendocument.spreadsheet",
        ".odp" => "application/vnd.oasis.opendocument.presentation",
        ".rtf" => "application/rtf",
        ".jpg" or ".jpeg" => "image/jpeg",
        ".png" => "image/png",
        ".bmp" => "image/bmp",
        ".webp" => "image/webp",
        ".gif" => "image/gif",
        ".tif" or ".tiff" => "image/tiff",
        ".heic" => "image/heic",
        ".heif" => "image/heif",
        ".txt" or ".log" or ".csv" or ".md" => "text/plain; charset=utf-8",
        ".dwg" => "application/acad",
        ".dxf" => "image/vnd.dxf",
        _ => "application/octet-stream"
    };
}
