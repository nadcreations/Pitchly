// Vendor-specific webhook normalizer. Keeps handleVoiceWebhook unaware of any
// particular vendor envelope by lifting parsing + shape-mapping out of it.
//
// Vapi sends server-messages wrapped in `{ message: { type, ... } }`. For the
// end-of-call-report event the relevant fields are:
//   - message.call.id          : vendor call id (matches sessions.vendor_call_id)
//   - message.messages         : array of { role, message, time, endTime,
//                                           secondsFromStart, duration, ... }
//                                role is one of "user" | "bot" | "system".
//                                "user" = the human seller; "bot" = the AI
//                                prospect persona we want stored as "prospect".
//                                "system" entries (assistant system prompt,
//                                debug events) are dropped.
//   - message.endedAt          : ISO timestamp
//   - message.durationSeconds  : number
//
// Each turn is normalized to { role, text, ts_ms_start, ts_ms_end } to match
// the Turn type that scoring.ts / claude.ts already consume — that way the
// score-session path is untouched.

export interface NormalizedTurn {
  role: "user" | "prospect";
  text: string;
  ts_ms_start: number;
  ts_ms_end: number;
}

export interface NormalizedEndOfCall {
  event: "end-of-call";
  call: { id: string };
  transcript: NormalizedTurn[];
  endedAt?: string;
  durationSeconds?: number;
}

interface VapiMessageTurn {
  role?: string;
  message?: string;
  time?: number;
  endTime?: number;
  secondsFromStart?: number;
  duration?: number;
}

interface VapiEnvelope {
  message?: {
    type?: string;
    call?: { id?: string };
    messages?: VapiMessageTurn[];
    endedAt?: string;
    startedAt?: string;
    durationSeconds?: number;
    endedReason?: string;
    transcript?: string;
    summary?: string;
  };
}

/**
 * Normalize a Vapi server-message envelope into the internal shape consumed by
 * `handleVoiceWebhook`. Returns null for any event other than
 * `end-of-call-report` so the handler can 200-ignore it.
 *
 * Throws nothing — all parsing failures degrade to a usable best-effort shape.
 * The handler's existing guards (no-session 404, MIN_USER_TURNS gate) then
 * apply normally.
 */
export function normalizeVapiWebhook(raw: unknown): NormalizedEndOfCall | null {
  if (!raw || typeof raw !== "object") return null;
  const env = raw as VapiEnvelope;
  const m = env.message;
  if (!m || m.type !== "end-of-call-report") return null;

  const rawTurns = Array.isArray(m.messages) ? m.messages : [];
  const transcript: NormalizedTurn[] = [];
  for (const t of rawTurns) {
    const role = mapRole(t.role);
    if (role === null) continue; // drop "system" / unknown
    const text = typeof t.message === "string" ? t.message : "";
    if (!text) continue; // drop empty utterances
    const ts_ms_start = typeof t.time === "number" ? t.time : 0;
    const ts_ms_end = typeof t.endTime === "number"
      ? t.endTime
      : typeof t.duration === "number"
      ? ts_ms_start + t.duration
      : ts_ms_start;
    transcript.push({ role, text, ts_ms_start, ts_ms_end });
  }

  return {
    event: "end-of-call",
    call: { id: m.call?.id ?? "" },
    transcript,
    endedAt: m.endedAt,
    durationSeconds: m.durationSeconds,
  };
}

function mapRole(r: unknown): "user" | "prospect" | null {
  if (r === "user") return "user";
  if (r === "bot" || r === "assistant") return "prospect";
  return null;
}
