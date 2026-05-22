-- Replace 0003's placeholder voice IDs ("voice_warm_male"/"voice_neutral_female")
-- with real ElevenLabs library voice IDs. These are public-library voices that
-- do not require any extra API key beyond the ElevenLabs key Vapi already uses.
--
-- Idempotent by design: matches on persona name, so re-running is a no-op once
-- the rows already carry the real IDs.

update personas set voice_id = 'ErXwobaYiN019PkySvjV' where name = 'Jordan Reyes';   -- Antoni (warm male)
update personas set voice_id = '21m00Tcm4TlvDq8ikWAM' where name = 'Priya Nair';     -- Rachel (calm professional female)
update personas set voice_id = 'pNInz6obpgDQGcFmaJgB' where name = 'Marcus Hale';    -- Adam (warm authoritative male)
update personas set voice_id = 'EXAVITQu4vr4xnSDxMaL' where name = 'Dana Whitfield'; -- Bella (soft female)
update personas set voice_id = 'TxGEqnHWrfWFTfGW9XjX' where name = 'Theo Banks';     -- Josh (deep calm male)
update personas set voice_id = 'MF3mGyEYCl7XYWbV9V6O' where name = 'Renee Costa';    -- Elli (warm female)
