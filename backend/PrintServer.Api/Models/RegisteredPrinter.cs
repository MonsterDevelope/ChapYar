namespace PrintServer.Api.Models;

public class RegisteredPrinter
{
    public int Id { get; set; }
    public string SystemName { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? Location { get; set; }
    public bool IsDefault { get; set; }
    public bool IsEnabled { get; set; } = true;
    public bool SupportsColor { get; set; }
    public bool SupportsDuplex { get; set; }
    public string DefaultPaperSize { get; set; } = "A4";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
