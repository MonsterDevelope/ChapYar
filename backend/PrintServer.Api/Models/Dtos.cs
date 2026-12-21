namespace PrintServer.Api.Models;

public record SystemPrinterDto(
    string SystemName,
    string DriverName,
    string PortName,
    string Status,
    bool IsOffline,
    bool IsDefaultOnWindows,
    bool IsRegistered,
    bool SupportsColor,
    bool SupportsDuplex,
    List<string> PaperSizes
);

public record RegisteredPrinterDto(
    int Id,
    string SystemName,
    string DisplayName,
    string? Description,
    string? Location,
    bool IsDefault,
    bool IsEnabled,
    bool SupportsColor,
    bool SupportsDuplex,
    string DefaultPaperSize,
    string LiveStatus,
    bool IsOffline,
    List<string> PaperSizes,
    DateTime CreatedAt
);

public class RegisterPrinterRequest
{
    public string SystemName { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? Location { get; set; }
    public bool IsDefault { get; set; }
    public bool IsEnabled { get; set; } = true;
    public string DefaultPaperSize { get; set; } = "A4";
}

public class UpdatePrinterRequest
{
    public string DisplayName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? Location { get; set; }
    public bool IsDefault { get; set; }
    public bool IsEnabled { get; set; } = true;
    public string DefaultPaperSize { get; set; } = "A4";
}

public class UploadInspectResponse
{
    public string FileId { get; set; } = string.Empty;
    public string FileName { get; set; } = string.Empty;
    public string DetectedCategory { get; set; } = string.Empty;
    public string ContentType { get; set; } = string.Empty;
    public long FileSizeBytes { get; set; }
    public int PageCount { get; set; }
    public bool PreviewAvailable { get; set; }
    public string PreviewUrl { get; set; } = string.Empty;
    public string? Warning { get; set; }
}

public class CreatePrintJobRequest
{
    public string FileId { get; set; } = string.Empty;
    public int PrinterId { get; set; }
    public int Copies { get; set; } = 1;
    public string? PageRange { get; set; }
    public string Orientation { get; set; } = "Auto";
    public string PaperSize { get; set; } = "A4";
    public string ColorMode { get; set; } = "Color";
    public string DuplexMode { get; set; } = "Simplex";
    public string ScaleMode { get; set; } = "Fit";
    public string FlipMode { get; set; } = "None";
    public string? SubmittedBy { get; set; }
}

public class BatchUploadItemResult
{
    public string FileName { get; set; } = string.Empty;
    public bool Success { get; set; }
    public UploadInspectResponse? File { get; set; }
    public string? Error { get; set; }
}

public class CreateBatchPrintJobsRequest
{
    public List<string> FileIds { get; set; } = [];
    public int PrinterId { get; set; }
    public int Copies { get; set; } = 1;
    public string? PageRange { get; set; }
    public string Orientation { get; set; } = "Auto";
    public string PaperSize { get; set; } = "A4";
    public string ColorMode { get; set; } = "Color";
    public string DuplexMode { get; set; } = "Simplex";
    public string ScaleMode { get; set; } = "Fit";
    public string FlipMode { get; set; } = "None";
    public string? SubmittedBy { get; set; }
}

public record SystemStatusDto(
    string MachineName,
    string OsDescription,
    bool LibreOfficeAvailable,
    string? LibreOfficePath,
    bool CadConverterAvailable,
    string? CadConverterName,
    int RegisteredPrinterCount,
    int SystemPrinterCount,
    int ActiveJobCount,
    int TotalJobCount
);
