enum Fixtures {
    static let scenario = """
    {"id":"sc1","slug":"htc-discovery-warm","title":"Warm Inbound Discovery",
     "stage":"discovery","difficulty":"easy","description":"d","is_active":true,"sort_order":1}
    """
    static let persona = """
    {"id":"p1","scenario_id":"sc1","name":"Jordan Reyes","voice_id":"voice_warm_male",
     "system_prompt":"BE JORDAN","difficulty":"easy"}
    """
    static let scorecard = """
    {"id":"sca1","session_id":"s1","overall":72,"letter":"C",
     "dimensions":[{"key":"rapport","label":"Rapport & Frame Control","score":70,"weight":0.15,
       "evidence_quote":"hi","ts_ms":1200}],
     "strengths":["a","b"],"gaps":["c","d"],
     "better_lines":[{"ts_ms":9000,"you_said":"x","suggested":"y","why":"z"}],
     "summary":"ok","rubric_version":"htc.v1","model_version":"claude-opus-4-7",
     "created_at":"2026-05-16T00:00:00Z"}
    """
    static let progress = """
    {"sessions_completed":3,"avg_overall":74,"per_dimension_avg":{"rapport":70},
     "best_grade":"B","last_session_at":"2026-05-16T00:00:00Z"}
    """
    static let progressNulls = """
    {"sessions_completed":0,"avg_overall":0,"per_dimension_avg":{},
     "best_grade":null,"last_session_at":null}
    """
    static let session = """
    {"id":"s1","scenario_id":"sc1","persona_id":"p1","status":"scored",
     "duration_seconds":240,"created_at":"2026-05-16T00:00:00Z"}
    """
    static let sessionNoDuration = """
    {"id":"s2","scenario_id":"sc1","persona_id":"p1","status":"scoring",
     "duration_seconds":null,"created_at":"2026-05-16T00:00:00Z"}
    """
    static let startSession = """
    {"sessionId":"s9","clientToken":"tok"}
    """
}
