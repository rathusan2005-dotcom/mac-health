import Foundation
import Testing
@testable import MacHealthCore

@Test func parsesAuditReportAndDerivedMetrics() throws {
    let json = """
    {
      "uptime_raw": "23:26  up 5 days,  4:14, 1 user, load averages: 7.04 7.90 10.02",
      "df": "/dev/disk3s5 460Gi 330Gi 72Gi 83%",
      "apfs_data": "Volume Name: Data\\n   Volume Used Space: 354.4 GB (354393817088 Bytes)\\n   Container Free Space: 77.7 GB (77650374656 Bytes)",
      "snapshots": {
        "count": 2,
        "items": ["com.apple.TimeMachine.2026-12-11-212920.local", "com.apple.TimeMachine.2026-12-11-222911.local"]
      },
      "downloads_large": [
        { "path": "/Users/rath/Downloads/BigInstaller.dmg", "size": "1.2G" }
      ],
      "trash_size_human": "42.0 MB",
      "top_caches": [
        { "name": "Homebrew", "path": "/Users/rath/Library/Caches/Homebrew", "size_bytes": 1961951232, "size_human": "1.83 GB" }
      ],
      "top_app_support": [],
      "swap_usage": "vm.swapusage: total = 1024.00M  used = 128.00M  free = 896.00M",
      "top_memory_apps": [
        { "app": "Arc Browser", "ram_mb": "1420.5 MB", "mem_pct": "8.9%", "cpu": "3.2%", "processes": 6 }
      ],
      "adobe_shield": {
        "dt_block_script_exists": true,
        "dt_block_daemon_exists": true,
        "agm_anti_piracy_installed": false,
        "agm_currently_running": false
      },
      "icloud": {
        "exists": true,
        "local_size_human": "4.2 GB",
        "cloud_trash_size_human": "0 B",
        "sync_status": "brctl status normal"
      },
      "hardware": {
        "battery": "      Cycle Count: 184\\n      Condition: Normal\\n      Maximum Capacity: 91%"
      }
    }
    """

    let report = try JSONDecoder().decode(AuditReport.self, from: Data(json.utf8))
    let disk = DiskMetrics.parse(apfsData: report.apfsData)
    #expect(abs(disk.usedGB - 354.4) < 0.01)
    #expect(abs(disk.freeGB - 77.7) < 0.01)
    #expect(abs(disk.totalGB - 432.1) < 0.01)

    let uptime = UptimeMetrics.parse(uptimeRaw: report.uptimeRaw)
    #expect(uptime.summary == "5d 4h")
    #expect(uptime.loadAverage == "7.04")
    #expect(!uptime.recommendRestart)

    let swap = SwapMetrics.parse(swapUsage: report.swapUsage)
    #expect(swap.usedText == "128.00M")

    #expect(report.adobeShield.isProtected)
    #expect(report.batterySummary == "Normal · 91% · 184 cycles")
}

@Test func parsesCleanupDryRunAndSnapshots() throws {
    let cacheJson = """
    {
      "action": "clean-caches",
      "dry_run": true,
      "total_freed": "2.20 GB",
      "items": [
        { "target": "/Users/rath/Library/Caches/Homebrew/downloads", "status": "Will Purge (Dry Run)", "freed": "1.79 GB", "bytes": 1917538304 }
      ]
    }
    """
    let cachePreview = try JSONDecoder().decode(CleanupResponse.self, from: Data(cacheJson.utf8))
    #expect(cachePreview.totalFreed == "2.20 GB")
    #expect(cachePreview.items.first?.displayName == "downloads")

    let snapJson = """
    {
      "action": "prune-snapshots",
      "dry_run": true,
      "count": 2,
      "items": [
        { "snapshot": "2026-12-11-212920", "status": "Will Delete (Dry Run)" }
      ]
    }
    """
    let snapPreview = try JSONDecoder().decode(SnapshotResponse.self, from: Data(snapJson.utf8))
    #expect(snapPreview.count == 2)
    #expect(snapPreview.items.first?.snapshot == "2026-12-11-212920")
}
