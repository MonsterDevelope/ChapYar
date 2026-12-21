namespace PrintServer.Api.Services;

public class PrintServerOptions
{
    public const string SectionName = "PrintServer";

    public string StoragePath { get; set; } = "AppData/Uploads";
    public string? LibreOfficePath { get; set; }
    public string? CadConverterPath { get; set; }
    public int MaxFileSizeMb { get; set; } = 50;
    public int FileRetentionHours { get; set; } = 24;
    public int RenderDpi { get; set; } = 300;
}
