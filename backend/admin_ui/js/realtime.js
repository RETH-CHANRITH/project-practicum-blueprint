/*
 * JobMatch Cambodia Admin Dashboard — Real-Time SSE Client (EP-44)
 *
 * Uses fetch() streaming with `Authorization: Bearer <token>` so JWTs never
 * appear in URLs, parses Server-Sent Events (`connected`, `admin_event`, keepalive
 * comments), and automatically reconnects with smooth exponential backoff.
 */

import { getApiBase, getToken } from "./api.js";

const INITIAL_BACKOFF_MS = 1200;
const MAX_BACKOFF_MS = 15000;

export function createAdminRealtimeClient({
  onStatus = () => {},
  onEvent = () => {},
  onAuthError = () => {},
} = {}) {
  let controller = null;
  let stopped = true;
  let retryTimer = null;
  let backoffMs = INITIAL_BACKOFF_MS;
  let status = "disconnected"; // disconnected | connecting | live | reconnecting

  function setStatus(next) {
    if (status === next) return;
    status = next;
    try {
      onStatus(next);
    } catch {
      /* ignore UI listener error */
    }
  }

  function clearRetry() {
    if (retryTimer) {
      clearTimeout(retryTimer);
      retryTimer = null;
    }
  }

  function scheduleReconnect() {
    if (stopped || !getToken()) return;
    clearRetry();
    setStatus("reconnecting");
    const delay = backoffMs;
    backoffMs = Math.min(Math.round(backoffMs * 1.8), MAX_BACKOFF_MS);
    retryTimer = setTimeout(() => {
      if (!stopped && getToken()) {
        connectLoop();
      }
    }, delay);
  }

  function dispatchBlock(rawBlock) {
    if (!rawBlock || !rawBlock.trim()) return;
    let eventName = "message";
    const dataLines = [];

    for (const line of rawBlock.split(/\r?\n/)) {
      if (!line || line.startsWith(":")) continue; // keepalive ping comment
      const colonIdx = line.indexOf(":");
      const field = colonIdx === -1 ? line : line.slice(0, colonIdx);
      const val = colonIdx === -1 ? "" : line.slice(colonIdx + 1).replace(/^ /, "");
      if (field === "event") eventName = val;
      else if (field === "data") dataLines.push(val);
    }

    if (!dataLines.length) return;
    const rawData = dataLines.join("\n");
    let parsed = null;
    try {
      parsed = JSON.parse(rawData);
    } catch {
      parsed = { raw: rawData };
    }

    if (eventName === "connected") {
      backoffMs = INITIAL_BACKOFF_MS;
      setStatus("live");
      return;
    }

    if (eventName === "admin_event") {
      try {
        onEvent(parsed);
      } catch {
        /* isolate UI handler errors */
      }
    }
  }

  async function connectLoop() {
    if (stopped) return;
    const token = getToken();
    if (!token) {
      setStatus("disconnected");
      return;
    }

    if (controller) {
      try {
        controller.abort();
      } catch {
        /* ignore */
      }
    }
    controller = new AbortController();
    setStatus(status === "live" ? "live" : "connecting");

    const url = `${getApiBase()}/api/v1/admin/events`;
    try {
      const resp = await fetch(url, {
        method: "GET",
        headers: {
          Authorization: `Bearer ${token}`,
          Accept: "text/event-stream",
          "Cache-Control": "no-cache",
        },
        signal: controller.signal,
      });

      if (resp.status === 401 || resp.status === 403) {
        stopped = true;
        setStatus("disconnected");
        onAuthError(resp.status);
        return;
      }

      if (!resp.ok || !resp.body) {
        throw new Error(`SSE HTTP ${resp.status}`);
      }

      backoffMs = INITIAL_BACKOFF_MS;
      setStatus("live");

      const reader = resp.body.getReader();
      const decoder = new TextDecoder("utf-8");
      let buffer = "";

      while (!stopped) {
        const { value, done } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });

        // SSE blocks are separated by blank lines (\n\n or \r\n\r\n)
        const parts = buffer.split(/\r?\n\r?\n/);
        buffer = parts.pop() || "";
        for (const block of parts) {
          dispatchBlock(block);
        }
      }

      if (!stopped) {
        scheduleReconnect();
      }
    } catch (err) {
      if (stopped || err?.name === "AbortError") return;
      scheduleReconnect();
    }
  }

  function handleOnline() {
    if (!stopped && status !== "live" && getToken()) {
      backoffMs = INITIAL_BACKOFF_MS;
      clearRetry();
      connectLoop();
    }
  }

  function handleVisibility() {
    if (document.visibilityState === "visible" && !stopped && status !== "live" && getToken()) {
      backoffMs = INITIAL_BACKOFF_MS;
      clearRetry();
      connectLoop();
    }
  }

  return {
    start() {
      if (!stopped && status === "live") return;
      stopped = false;
      backoffMs = INITIAL_BACKOFF_MS;
      clearRetry();
      window.addEventListener("online", handleOnline);
      document.addEventListener("visibilitychange", handleVisibility);
      connectLoop();
    },

    stop() {
      stopped = true;
      clearRetry();
      window.removeEventListener("online", handleOnline);
      document.removeEventListener("visibilitychange", handleVisibility);
      if (controller) {
        try {
          controller.abort();
        } catch {
          /* ignore */
        }
        controller = null;
      }
      setStatus("disconnected");
    },

    getStatus() {
      return status;
    },

    isLive() {
      return status === "live";
    },
  };
}
