export type SessionStatus =
  | "created"
  | "in_progress"
  | "completed"
  | "scoring"
  | "scored"
  | "failed"
  | "abandoned";

export interface Turn {
  role: "user" | "prospect";
  text: string;
  ts_ms_start: number;
  ts_ms_end: number;
}

export interface ScoreDimension {
  key: string;
  label: string;
  score: number;
  weight: number;
  evidence_quote: string;
  ts_ms: number;
}

export interface BetterLine {
  ts_ms: number;
  you_said: string;
  suggested: string;
  why: string;
}

export interface Scorecard {
  overall: number;
  letter: "A" | "B" | "C" | "D" | "F";
  dimensions: ScoreDimension[];
  strengths: string[];
  gaps: string[];
  better_lines: BetterLine[];
  summary: string;
}
