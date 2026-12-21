namespace PrintServer.Api.Models;

public class PrintJob
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public int PrinterId { get; set; }
    public string PrinterSystemName { get; set; } = string.Empty;
    public string PrinterDisplayName { get; set; } = string.Empty;

    public string OriginalFileName { get; set; } = string.Empty;
    public string DetectedCategory { get; set; } = "Unknown"; // PDF, Office, Image, Text
    public string ContentType { get; set; } = "application/octet-stream";
    public long FileSizeBytes { get; set; }

    public string StoredFilePath { get; set; } = string.Empty;
    public string? PdfFilePath { get; set; }
    public int? TotalPages { get; set; }

    // Print Settings
    public int Copies { get; set; } = 1;
    public string? PageRange { get; set; }
    public string Orientation { get; set; } = "Auto"; // Auto, Portrait, Landscape
    public string PaperSize { get; set; } = "A4";
    public string ColorMode { get; set; } = "Color"; // Color, Grayscale
    public string DuplexMode { get; set; } = "Simplex"; // Simplex, LongEdge, ShortEdge
    public string ScaleMode { get; set; } = "Fit"; // Fit, Actual
    public string FlipMode { get; set; } = "None"; // None, Horizontal, Vertical, Both

    public string Status { get; set; } = "Queued"; // Queued, Converting, Printing, Completed, Failed, Cancelled
    public string? ErrorMessage { get; set; }
    public string? SubmittedBy { get; set; }

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? CompletedAt { get; set; }
}
