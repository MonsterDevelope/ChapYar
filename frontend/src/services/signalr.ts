import * as signalR from '@microsoft/signalr'
import type { PrintJob } from './api'

type JobListener = (job: PrintJob) => void

class PrintSignalRClient {
  private connection: signalR.HubConnection | null = null
  private listeners = new Set<JobListener>()
  private started = false

  async start() {
    if (this.started) return
    this.started = true

    this.connection = new signalR.HubConnectionBuilder()
      .withUrl('/hubs/print')
      .withAutomaticReconnect([0, 2000, 5000, 10000, 30000])
      .configureLogging(signalR.LogLevel.Warning)
      .build()

    this.connection.on('JobUpdated', (job: PrintJob) => {
      this.listeners.forEach((cb) => cb(job))
    })

    try {
      await this.connection.start()
    } catch {
      // Will retry automatically on next interaction or manual refresh
      this.started = false
    }
  }

  onJobUpdated(cb: JobListener): () => void {
    this.listeners.add(cb)
    return () => {
      this.listeners.delete(cb)
    }
  }
}

export const printHub = new PrintSignalRClient()
