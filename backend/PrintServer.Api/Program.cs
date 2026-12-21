using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.FileProviders;
using PrintServer.Api.Data;
using PrintServer.Api.Hubs;
using PrintServer.Api.Services;
using QuestPDF.Drawing;
using QuestPDF.Infrastructure;

QuestPDF.Settings.License = LicenseType.Community;
QuestPDF.Settings.UseSystemFonts = true;

foreach (var fontFile in new[] { @"C:\Windows\Fonts\tahoma.ttf", @"C:\Windows\Fonts\tahomabd.ttf" })
{
    if (File.Exists(fontFile))
    {
        using var fs = File.OpenRead(fontFile);
        FontManager.RegisterFontFromStream(fs);
    }
}

var builder = WebApplication.CreateBuilder(new WebApplicationOptions
{
    Args = args,
    ContentRootPath = AppContext.BaseDirectory
});

builder.Host.UseWindowsService();

builder.Services.Configure<PrintServerOptions>(
    builder.Configuration.GetSection(PrintServerOptions.SectionName));

// SQLite database in AppData
var dataDir = Path.Combine(builder.Environment.ContentRootPath, "AppData");
Directory.CreateDirectory(dataDir);
var dbPath = Path.Combine(dataDir, "printserver.db");

builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlite($"Data Source={dbPath}"));

builder.Services.AddSingleton<FileDetectorService>();
builder.Services.AddSingleton<CadToPdfRenderer>();
builder.Services.AddSingleton<OpenXmlToPdfRenderer>();
builder.Services.AddSingleton<LegacyOfficeToPdfRenderer>();
builder.Services.AddSingleton<DocumentConverterService>();
builder.Services.AddSingleton<WindowsPrinterService>();
builder.Services.AddSingleton<UploadedFileStore>();
builder.Services.AddSingleton<PrintQueueService>();
builder.Services.AddSingleton<PrinterAutoSyncService>();

builder.Services.AddHostedService<PrintWorkerService>();
builder.Services.AddHostedService<TempFileCleanupService>();
builder.Services.AddHostedService(sp => sp.GetRequiredService<PrinterAutoSyncService>());

builder.Services.AddControllers();
builder.Services.AddSignalR();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
    {
        policy
            .SetIsOriginAllowed(_ => true)
            .AllowAnyHeader()
            .AllowAnyMethod()
            .AllowCredentials();
    });
});

var app = builder.Build();

// Ensure SQLite DB schema exists and add any new columns safely
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    db.Database.EnsureCreated();

    var conn = db.Database.GetDbConnection();
    conn.Open();
    using (var cmd = conn.CreateCommand())
    {
        cmd.CommandText = "PRAGMA table_info(PrintJobs);";
        var hasFlipMode = false;
        using (var reader = cmd.ExecuteReader())
        {
            while (reader.Read())
            {
                if (string.Equals(reader.GetString(1), "FlipMode", StringComparison.OrdinalIgnoreCase))
                    hasFlipMode = true;
            }
        }
        if (!hasFlipMode)
        {
            cmd.CommandText = "ALTER TABLE PrintJobs ADD COLUMN FlipMode TEXT NOT NULL DEFAULT 'None';";
            cmd.ExecuteNonQuery();
        }
    }
    conn.Close();
}

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseCors();

// Diagnostic request logger (writes to console + AppData/requests.log)
var logFilePath = Path.Combine(dataDir, "requests.log");
app.Use(async (context, next) =>
{
    var sw = System.Diagnostics.Stopwatch.StartNew();
    await next();
    sw.Stop();
    var line = $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {context.Connection.RemoteIpAddress} {context.Request.Method} {context.Request.Path}{context.Request.QueryString} -> {context.Response.StatusCode} ({sw.ElapsedMilliseconds}ms) CT={context.Request.ContentType ?? "-"}";
    app.Logger.LogInformation("{RequestLine}", line);
    try { await File.AppendAllTextAsync(logFilePath, line + Environment.NewLine); } catch { }
});

// Serve PWA static files from local wwwroot (if present in dev) OR embedded inside single-file ChapYar.exe
var providers = new List<IFileProvider>();
var physicalWwwroot = Path.Combine(app.Environment.ContentRootPath, "wwwroot");
if (Directory.Exists(physicalWwwroot))
{
    providers.Add(new PhysicalFileProvider(physicalWwwroot));
}
providers.Add(new ManifestEmbeddedFileProvider(typeof(Program).Assembly, "wwwroot"));
var spaFileProvider = providers.Count == 1 ? providers[0] : new CompositeFileProvider(providers);

app.UseDefaultFiles(new DefaultFilesOptions { FileProvider = spaFileProvider });
app.UseStaticFiles(new StaticFileOptions { FileProvider = spaFileProvider });

app.MapControllers();
app.MapHub<PrintHub>("/hubs/print");

// SPA fallback to embedded or physical index.html
app.MapFallback(async context =>
{
    var indexFile = spaFileProvider.GetFileInfo("index.html");
    if (!indexFile.Exists)
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return;
    }
    context.Response.ContentType = "text/html; charset=utf-8";
    await using var stream = indexFile.CreateReadStream();
    await stream.CopyToAsync(context.Response.Body);
});

app.Run();
