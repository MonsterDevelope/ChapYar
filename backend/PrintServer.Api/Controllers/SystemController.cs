using System.Runtime.InteropServices;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using PrintServer.Api.Data;
using PrintServer.Api.Models;
using PrintServer.Api.Services;

namespace PrintServer.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class SystemController(
    AppDbContext db,
    DocumentConverterService converter,
    WindowsPrinterService printerService) : ControllerBase
{
    [HttpGet("status")]
    public async Task<ActionResult<SystemStatusDto>> GetStatus(CancellationToken ct)
    {
        var loPath = converter.FindLibreOfficePath();
        var (cadPath, cadName) = converter.FindCadConverter();
        var registeredCount = await db.RegisteredPrinters.CountAsync(ct);
        var systemPrinters = printerService.DiscoverSystemPrinters([]);
        var activeJobs = await db.PrintJobs.CountAsync(j => j.Status == "Queued" || j.Status == "Converting" || j.Status == "Printing", ct);
        var totalJobs = await db.PrintJobs.CountAsync(ct);

        return Ok(new SystemStatusDto(
            MachineName: Environment.MachineName,
            OsDescription: RuntimeInformation.OSDescription,
            LibreOfficeAvailable: !string.IsNullOrEmpty(loPath),
            LibreOfficePath: loPath,
            CadConverterAvailable: !string.IsNullOrEmpty(cadPath),
            CadConverterName: cadName,
            RegisteredPrinterCount: registeredCount,
            SystemPrinterCount: systemPrinters.Count,
            ActiveJobCount: activeJobs,
            TotalJobCount: totalJobs
        ));
    }

    [HttpGet("ios-shortcut")]
    public IActionResult DownloadIosShortcut()
    {
        var shareUrl = $"{Request.Scheme}://{Request.Host}/api/files/quick-share";
        var actionUuid = Guid.NewGuid().ToString().ToUpperInvariant();

        var plist = $"""
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>WFWorkflowMinimumClientVersion</key>
  <integer>900</integer>
  <key>WFWorkflowMinimumClientVersionString</key>
  <string>900</string>
  <key>WFWorkflowIcon</key>
  <dict>
    <key>WFWorkflowIconStartColor</key>
    <integer>4274264319</integer>
    <key>WFWorkflowIconGlyphNumber</key>
    <integer>59771</integer>
  </dict>
  <key>WFWorkflowTypes</key>
  <array>
    <string>ActionExtension</string>
  </array>
  <key>WFWorkflowInputContentItemClasses</key>
  <array>
    <string>WFGenericFileContentItem</string>
    <string>WFPDFContentItem</string>
    <string>WFImageContentItem</string>
    <string>WFStringContentItem</string>
  </array>
  <key>WFWorkflowActions</key>
  <array>
    <dict>
      <key>WFWorkflowActionIdentifier</key>
      <string>is.workflow.actions.downloadurl</string>
      <key>WFWorkflowActionParameters</key>
      <dict>
        <key>UUID</key>
        <string>{actionUuid}</string>
        <key>WFURL</key>
        <string>{shareUrl}</string>
        <key>WFHTTPMethod</key>
        <string>POST</string>
        <key>WFHTTPBodyType</key>
        <string>Form</string>
        <key>WFFormValues</key>
        <dict>
          <key>Value</key>
          <dict>
            <key>WFDictionaryFieldValueItems</key>
            <array>
              <dict>
                <key>WFItemType</key>
                <integer>5</integer>
                <key>WFKey</key>
                <dict>
                  <key>Value</key>
                  <dict>
                    <key>string</key>
                    <string>files</string>
                  </dict>
                  <key>WFSerializationType</key>
                  <string>WFTextTokenString</string>
                </dict>
                <key>WFValue</key>
                <dict>
                  <key>Value</key>
                  <dict>
                    <key>Type</key>
                    <string>ExtensionInput</string>
                  </dict>
                  <key>WFSerializationType</key>
                  <string>WFTextTokenAttachment</string>
                </dict>
              </dict>
            </array>
          </dict>
          <key>WFSerializationType</key>
          <string>WFDictionaryFieldValue</string>
        </dict>
      </dict>
    </dict>
    <dict>
      <key>WFWorkflowActionIdentifier</key>
      <string>is.workflow.actions.openurl</string>
      <key>WFWorkflowActionParameters</key>
      <dict>
        <key>WFInput</key>
        <dict>
          <key>Value</key>
          <dict>
            <key>OutputUUID</key>
            <string>{actionUuid}</string>
            <key>Type</key>
            <string>ActionOutput</string>
            <key>OutputName</key>
            <string>Contents of URL</string>
          </dict>
          <key>WFSerializationType</key>
          <string>WFTextTokenAttachment</string>
        </dict>
      </dict>
    </dict>
  </array>
</dict>
</plist>
""";

        var bytes = System.Text.Encoding.UTF8.GetBytes(plist);
        return File(bytes, "application/octet-stream", "ChapYar-iPhone.shortcut");
    }
}
