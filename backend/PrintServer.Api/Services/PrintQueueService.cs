using System.Threading.Channels;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Data;
using PrintServer.Api.Hubs;
using PrintServer.Api.Models;

namespace PrintServer.Api.Services;

public class PrintQueueService
{
    private readonly Channel<Guid> _channel = Channel.CreateUnbounded<Guid>();

    public ValueTask EnqueueAsync(Guid jobId, CancellationToken ct = default)
        => _channel.Writer.WriteAsync(jobId, ct);

    public IAsyncEnumerable<Guid> DequeueAllAsync(CancellationToken ct)
        => _channel.Reader.ReadAllAsync(ct);
}

public class PrintWorkerService(
    PrintQueueService queue,
    IServiceScopeFactory scopeFactory,
    IHubContext<PrintHub> hubContext,
    ILogger<PrintWorkerService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        logger.LogInformation("PrintWorkerService started.");

        await foreach (var jobId in queue.DequeueAllAsync(stoppingToken))
        {
            try
            {
                await ProcessJobAsync(jobId, stoppingToken);
            }
            catch (Exception ex)
            {
                logger.LogError(ex, "Unhandled error processing print job {JobId}", jobId);
            }
        }
    }

    private async Task ProcessJobAsync(Guid jobId, CancellationToken ct)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var converter = scope.ServiceProvider.GetRequiredService<DocumentConverterService>();
        var printerService = scope.ServiceProvider.GetRequiredService<WindowsPrinterService>();

        var job = await db.PrintJobs.FirstOrDefaultAsync(j => j.Id == jobId, ct);
        if (job is null || job.Status == "Cancelled")
            return;

        try
        {
            // Ensure PDF exists
            if (string.IsNullOrWhiteSpace(job.PdfFilePath) || !File.Exists(job.PdfFilePath))
            {
                job.Status = "Converting";
                await db.SaveChangesAsync(ct);
                await NotifyJobAsync(job, ct);

                var outDir = Path.GetDirectoryName(job.StoredFilePath) ?? Path.GetTempPath();
                var result = await converter.ConvertToPdfAsync(job.StoredFilePath, job.DetectedCategory, outDir, ct);
                job.PdfFilePath = result.PdfPath;
                job.TotalPages = result.PageCount;
            }

            // Re-check cancellation before sending to physical printer
            await db.Entry(job).ReloadAsync(ct);
            if (job.Status == "Cancelled")
                return;

            job.Status = "Printing";
            await db.SaveChangesAsync(ct);
            await NotifyJobAsync(job, ct);

            await printerService.PrintPdfAsync(job, ct);

            job.Status = "Completed";
            job.CompletedAt = DateTime.UtcNow;
            job.ErrorMessage = null;
            await db.SaveChangesAsync(ct);
            await NotifyJobAsync(job, ct);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Print job {JobId} failed", jobId);
            job.Status = "Failed";
            job.ErrorMessage = ex.Message;
            job.CompletedAt = DateTime.UtcNow;
            await db.SaveChangesAsync(ct);
            await NotifyJobAsync(job, ct);
        }
    }

    private Task NotifyJobAsync(PrintJob job, CancellationToken ct)
        => hubContext.Clients.All.SendAsync("JobUpdated", job, ct);
}
