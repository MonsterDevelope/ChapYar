using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Models;

namespace PrintServer.Api.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<RegisteredPrinter> RegisteredPrinters => Set<RegisteredPrinter>();
    public DbSet<PrintJob> PrintJobs => Set<PrintJob>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<RegisteredPrinter>(entity =>
        {
            entity.HasKey(e => e.Id);
            entity.HasIndex(e => e.SystemName).IsUnique();
            entity.Property(e => e.SystemName).HasMaxLength(256).IsRequired();
            entity.Property(e => e.DisplayName).HasMaxLength(256).IsRequired();
            entity.Property(e => e.DefaultPaperSize).HasMaxLength(64);
        });

        modelBuilder.Entity<PrintJob>(entity =>
        {
            entity.HasKey(e => e.Id);
            entity.HasIndex(e => e.CreatedAt);
            entity.HasIndex(e => e.Status);
            entity.Property(e => e.OriginalFileName).HasMaxLength(512).IsRequired();
            entity.Property(e => e.Status).HasMaxLength(32).IsRequired();
        });
    }
}
