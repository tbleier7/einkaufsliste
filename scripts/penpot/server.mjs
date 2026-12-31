import { PenpotRpcClient, PenpotStaleWriteError } from '@ai-dala/penpot-headless/dist/rpc-client.js'

// 0.3.0 treats every lagged entry as a competing writer. Penpot Cloud
// also echoes our own write here, with the old revision at the top level.
const update = PenpotRpcClient.prototype.updateFile
PenpotRpcClient.prototype.updateFile = async function (fileId, revn, vern, changes, sessionId = crypto.randomUUID()) {
  try {
    return await update.call(this, fileId, revn, vern, changes, sessionId)
  } catch (error) {
    if (!(error instanceof PenpotStaleWriteError)) throw error
    const { result } = error
    const [echo] = result.lagged
    if (result.revn !== revn || result.lagged.length !== 1 ||
        echo.fileId !== fileId || echo.sessionId !== sessionId || echo.revn !== revn + 1) {
      throw error
    }
    return { ...result, revn: echo.revn, lagged: [] }
  }
}

await import('@ai-dala/penpot-headless/dist/server.js')
