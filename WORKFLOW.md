# Daily Animation Video Workflow (5–10 min, AI-generated)

Goal: publish one 5–10 minute AI-generated animation video every day, in a repeatable ~4–6 hour block.

## Daily schedule (with automated reminders)

| Time | Stage | Output |
|------|-------|--------|
| 09:00 | 1. Plan & Script | Topic chosen, full script written |
| 14:00 | 2. Produce | Voiceover + animated scenes generated, rough cut assembled |
| 19:00 | 3. Polish & Publish | Final edit, thumbnail, title, description, scheduled upload |
| 22:00 | 4. Review (Mon–Fri) | Analytics logged, tomorrow's topic pre-selected |

## Stage 1 — Plan & Script (09:00–13:00)

1. Pick today's topic:
   - Check `content-calendar.md` for the pre-planned slot.
   - Fallback: pick from the idea backlog (bottom of the calendar file).
2. Research in 15 min max: 3 competitor videos on the topic — note their hook and structure.
3. Write the script using `templates/script-template.md`:
   - Hook in first 8 seconds (question, bold claim, or visual gag).
   - 3–5 sections, each 60–90 seconds.
   - ~140 words per minute → target **700–1,400 words** total.
4. Break the script into scenes (one scene ≈ 10–20 seconds of video) in the scene table.
5. Save as `videos/YYYY-MM-DD-title/script.md`.

## Stage 2 — Produce (14:00–18:00)

1. **Voiceover**: generate narration from the script (ElevenLabs / your TTS tool of choice). One file per scene, or one full take + chapter markers. Listen once for mispronunciations.
2. **Visuals**: generate one visual per scene with a consistent style prompt:
   - Keep a fixed style prefix in `templates/style-prefix.txt` so every video looks like the same channel.
   - Character/scene consistency: reuse the same reference image across scenes.
3. **Animate**: turn stills into clips (Kling / Runway / Pika / etc.), 5–15 s each, matching the voiceover timing.
4. **Assemble rough cut** in your editor (DaVinci Resolve / CapCut / Premiere):
   - Lay voiceover first, then place clips to fit.
   - Add captions/subtitles (most watch without sound).
   - Add background music at −18 to −22 dB under voice.
5. Save project + assets in `videos/YYYY-MM-DD-title/`.

## Stage 3 — Polish & Publish (19:00–21:00)

1. Watch the full video once, cut anything that drags; check pacing against the 5–10 min target.
2. Thumbnail: use `templates/thumbnail-brief.md`. Max 3 elements, readable at 20% size, high contrast face/expression.
3. Upload and fill metadata using `templates/publish-checklist.md`:
   - Title: ≤ 60 chars, keyword first, curiosity gap (5 title variants → pick best).
   - Description: hook line, 3-line summary, chapters, 3–5 hashtags.
   - Chapters, cards, end screen → next video.
   - Schedule for your peak hour (check Analytics → Audience → When your viewers are on YouTube).
4. Add to `content-calendar.md` row for today: title, status = published, link.

## Stage 4 — Review (22:00, weekdays only)

1. Log yesterday's video metrics in the calendar: views, CTR, avg. duration after 24 h.
2. Rule of thumb: CTR < 4% → fix thumbnail/title; avg. view duration < 30% → fix hook.
3. Pre-select tomorrow's topic and write its one-line premise in the calendar.

## Batch days (optional but recommended)

- **Sunday**: plan 7 topics + write 3–4 scripts for the week.
- **Monday batch**: generate all voiceovers for the week in one session.
- This keeps daily execution to ~4 hours instead of 6.

## Folder structure

```
youtube-workflow/
├── WORKFLOW.md              ← this file
├── content-calendar.md      ← topics, status, metrics
├── templates/
│   ├── script-template.md
│   ├── publish-checklist.md
│   ├── thumbnail-brief.md
│   └── style-prefix.txt
└── videos/
    └── YYYY-MM-DD-title/    ← script, audio, scenes, final export
```
