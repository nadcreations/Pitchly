import type { Turn, Scorecard, SessionStatus } from "./types.ts";

export interface SessionRecord {
  id: string;
  user_id: string;
  status: SessionStatus;
  turns: Turn[];
}

export interface DbPort {
  getSession(sessionId: string): Promise<SessionRecord | null>;
  saveScorecard(sessionId: string, sc: Scorecard, rubricVersion: string, modelVersion: string): Promise<void>;
  setSessionStatus(sessionId: string, status: SessionStatus): Promise<void>;
  updateProgress(userId: string): Promise<void>;
}
