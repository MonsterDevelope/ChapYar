using System.Collections.Concurrent;
using Microsoft.Extensions.Options;

namespace PrintServer.Api.Services;

public record StagedFileRecord(
    string FileId,
    string OriginalFileName,
    string DetectedCategory,
    string ContentType,
    long FileSizeBytes,
    string StoredFilePath,
    string? PdfFilePath,
    int PageCount,
    DateTime CreatedAt
);

public class UploadedFileStore
{
    private readonly ConcurrentDictionary<string, StagedFileRecord> _staged = new();
    private readonly ConcurrentDictionary<string, (List<string> FileIds, DateTime ExpiresAt)> _recentSharesByIp = new();
    private readonly string _baseDir;

    public void RememberRecentShare(string clientIp, List<string> fileIds)
    {
        if (string.IsNullOrWhiteSpace(clientIp) || fileIds.Count == 0) return;
        var now = DateTime.UtcNow;
        _recentSharesByIp.AddOrUpdate(
            clientIp,
            _ => (new List<string>(fileIds), now.AddMinutes(2)),
            (_, existing) =>
            {
                var list = existing.ExpiresAt >= now ? new List<string>(existing.FileIds) : new List<string>();
                foreach (var id in fileIds)
                {
                    if (!list.Contains(id))
                        list.Add(id);
                }
                return (list, now.AddMinutes(2));
            }
        );
    }

    public List<string>? ConsumeRecentShare(string clientIp)
    {
        if (string.IsNullOrWhiteSpace(clientIp)) return null;
        if (_recentSharesByIp.TryRemove(clientIp, out var entry) && entry.ExpiresAt >= DateTime.UtcNow)
            return entry.FileIds;
        return null;
    }

    public UploadedFileStore(IOptions<PrintServerOptions> options, IWebHostEnvironment env)
    {
        var configured = options.Value.StoragePath;
        _baseDir = Path.IsPathRooted(configured)
            ? configured
            : Path.Combine(env.ContentRootPath, configured);
        Directory.CreateDirectory(_baseDir);
    }

    public string CreateJobDirectory(string fileId)
    {
        var dir = Path.Combine(_baseDir, fileId);
        Directory.CreateDirectory(dir);
        return dir;
    }

    public void Register(StagedFileRecord record) => _staged[record.FileId] = record;

    public bool TryGet(string fileId, out StagedFileRecord? record) => _staged.TryGetValue(fileId, out record);

    public void CleanupOlderThan(TimeSpan maxAge)
    {
        var cutoff = DateTime.UtcNow - maxAge;
        foreach (var kv in _staged)
        {
            if (kv.Value.CreatedAt < cutoff)
                _staged.TryRemove(kv.Key, out _);
        }

        if (!Directory.Exists(_baseDir)) return;
        foreach (var dir in Directory.GetDirectories(_baseDir))
        {
            try
            {
                var info = new DirectoryInfo(dir);
                if (info.CreationTimeUtc < cutoff)
                    info.Delete(recursive: true);
            }
            catch
            {
                // Ignore files in use
            }
        }
    }
}

public class TempFileCleanupService(
    UploadedFileStore fileStore,
    IOptions<PrintServerOptions> options,
    ILogger<TempFileCleanupService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await Task.Delay(TimeSpan.FromHours(1), stoppingToken);
                var hours = Math.Max(1, options.Value.FileRetentionHours);
                fileStore.CleanupOlderThan(TimeSpan.FromHours(hours));
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "Temp file cleanup failed");
            }
        }
    }
}
