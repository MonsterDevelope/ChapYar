using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Data;
using PrintServer.Api.Models;

namespace PrintServer.Api.Services;

public class PrinterAutoSyncService(
    IServiceScopeFactory scopeFactory,
    WindowsPrinterService printerService,
    ILogger<PrinterAutoSyncService> logger) : BackgroundService
{
    public async Task<int> SyncNowAsync(CancellationToken ct = default)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

        var existingNames = await db.RegisteredPrinters
            .Select(p => p.SystemName)
            .ToListAsync(ct);

        var existingSet = new HashSet<string>(existingNames, StringComparer.OrdinalIgnoreCase);
        var discovered = printerService.DiscoverSystemPrinters(existingSet);

        var hasDefault = await db.RegisteredPrinters.AnyAsync(p => p.IsDefault, ct);
        var addedCount = 0;

        foreach (var sp in discovered)
        {
            if (existingSet.Contains(sp.SystemName))
                continue;

            var shouldBeDefault = !hasDefault && sp.IsDefaultOnWindows;
            if (shouldBeDefault)
                hasDefault = true;

            db.RegisteredPrinters.Add(new RegisteredPrinter
            {
                SystemName = sp.SystemName,
                DisplayName = sp.SystemName,
                IsDefault = shouldBeDefault,
                IsEnabled = true,
                SupportsColor = sp.SupportsColor,
                SupportsDuplex = sp.SupportsDuplex,
                DefaultPaperSize = sp.PaperSizes.Contains("A4") ? "A4" : (sp.PaperSizes.FirstOrDefault() ?? "A4"),
                CreatedAt = DateTime.UtcNow
            });
            addedCount++;
        }

        if (addedCount > 0)
        {
            await db.SaveChangesAsync(ct);

            // Ensure at least one printer is marked default if Windows default wasn't matched
            if (!hasDefault)
            {
                var first = await db.RegisteredPrinters.OrderBy(p => p.Id).FirstOrDefaultAsync(ct);
                if (first is not null)
                {
                    first.IsDefault = true;
                    await db.SaveChangesAsync(ct);
                }
            }

            logger.LogInformation("Auto-synced {Count} Windows printer(s) into database.", addedCount);
        }

        return addedCount;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // Initial sync immediately on startup
        try
        {
            await SyncNowAsync(stoppingToken);
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Initial Windows printer auto-sync failed.");
        }

        // Periodically check for newly installed/connected Windows printers every 60 seconds
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(60), stoppingToken);
                await SyncNowAsync(stoppingToken);
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "Periodic Windows printer auto-sync failed.");
            }
        }
    }
}
