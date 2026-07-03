export interface CreateCallArgs {
  systemPrompt: string;
  voiceId: string;
  webhookUrl: string;
  sessionId: string;
}

export interface CreateCallResult {
  vendorCallId: string;
  clientToken: string;
}

export interface VoiceVendorClient {
  createCall(a: CreateCallArgs): Promise<CreateCallResult>;
}

export class FakeVoiceVendor implements VoiceVendorClient {
  createCall(a: CreateCallArgs): Promise<CreateCallResult> {
    return Promise.resolve({
      vendorCallId: `fake-call-${a.sessionId}`,
      clientToken: `fake-token-${a.sessionId}`,
    });
  }
}

// Vapi specifics isolated here. Exact field names verified during the vendor spike.
export class VapiVoiceVendor implements VoiceVendorClient {
  constructor(
    private apiKey: string,
    private webhookSecret: string,
    private fetchImpl: typeof fetch = fetch,
  ) {}

  async createCall(a: CreateCallArgs): Promise<CreateCallResult> {
    const res = await this.fetchImpl("https://api.vapi.ai/call/web", {
      method: "POST",
      headers: { authorization: `Bearer ${this.apiKey}`, "content-type": "application/json" },
      body: JSON.stringify({
        assistant: {
          model: {
            provider: "anthropic",
            model: Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-4-7",
            messages: [{ role: "system", content: a.systemPrompt }],
          },
          voice: { provider: "11labs", voiceId: a.voiceId },
        },
        metadata: { sessionId: a.sessionId },
        // server.secret is sent back by Vapi as the `x-vapi-secret` header on
        // each server-message callback so the webhook can authenticate it.
        server: { url: a.webhookUrl, secret: this.webhookSecret },
      }),
    });
    if (!res.ok) {
      const errText = await res.text().catch(() => "");
      throw new Error(
        `vendor createCall failed: ${res.status}${errText ? `: ${errText.slice(0, 300)}` : ""}`,
      );
    }
    let d: { id?: string; token?: string };
    try {
      d = await res.json() as { id?: string; token?: string };
    } catch {
      throw new Error("Vapi returned 2xx but the body was not valid JSON");
    }
    if (!d.id || !d.token) {
      throw new Error(
        `Vapi response missing id or token; got: ${JSON.stringify(d).slice(0, 200)}`,
      );
    }
    return { vendorCallId: d.id, clientToken: d.token };
  }
}
