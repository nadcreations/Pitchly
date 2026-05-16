export interface CreateCallArgs {
  systemPrompt: string; voiceId: string; webhookUrl: string; sessionId: string;
}
export interface CreateCallResult { vendorCallId: string; clientToken: string; }

export interface VoiceVendorClient {
  createCall(a: CreateCallArgs): Promise<CreateCallResult>;
}

export class FakeVoiceVendor implements VoiceVendorClient {
  createCall(a: CreateCallArgs): Promise<CreateCallResult> {
    return Promise.resolve({ vendorCallId: `fake-call-${a.sessionId}`, clientToken: `fake-token-${a.sessionId}` });
  }
}

// Vapi specifics isolated here. Exact field names verified during the vendor spike.
export class VapiVoiceVendor implements VoiceVendorClient {
  constructor(private apiKey: string, private fetchImpl: typeof fetch = fetch) {}
  async createCall(a: CreateCallArgs): Promise<CreateCallResult> {
    const res = await this.fetchImpl("https://api.vapi.ai/call/web", {
      method: "POST",
      headers: { authorization: `Bearer ${this.apiKey}`, "content-type": "application/json" },
      body: JSON.stringify({
        assistant: {
          model: { provider: "anthropic", model: Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-4-7",
            messages: [{ role: "system", content: a.systemPrompt }] },
          voice: { provider: "11labs", voiceId: a.voiceId },
        },
        metadata: { sessionId: a.sessionId },
        server: { url: a.webhookUrl },
      }),
    });
    if (!res.ok) throw new Error(`vendor createCall failed: ${res.status}`);
    const d = await res.json();
    return { vendorCallId: d.id, clientToken: d.token };
  }
}
