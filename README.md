# AI Lead Qualification & Reply Agent (n8n)

An n8n workflow that turns raw website contact-form submissions into qualified, routed, CRM-tracked leads, with an AI-drafted reply that a human approves in one tap on Telegram before it is sent.

```
Website form ──POST──▶ Webhook ─▶ Validate & normalise ─▶ 202 / 400
                                          │
                                          ▼
                          Skip duplicates (lead_id seen before?)
                                          │
                                          ▼
                    LLM qualification (strict JSON schema, 3 retries)
                                          │
                                          ▼
                   Deterministic guardrails (clamp, spam rules, routing)
                                          │
                                          ▼
                     Google Sheets CRM upsert (keyed on lead_id)
                                          │
              ┌───────────────────────────┼───────────────────────┐
             hot                       standard                  spam
              │                           │                        │
   Telegram: approve AI draft?    Template acknowledgement     logged only
        │            │                 (Gmail)
     approve       reject
        │            │
  Gmail: send    human takeover
   AI reply          │
        └──────┬─────┘
               ▼
     CRM update (final status)

Any failure anywhere ─▶ Error workflow ─▶ Telegram alert with execution link
```

## Why it is built this way

| Decision | Why |
|---|---|
| **Respond 202 before calling the AI** | The website should never wait 5–10 s on an LLM or time out. The form gets an instant answer with a `lead_id`, and the heavy work continues asynchronously. |
| **Validation in code, 400 with reasons** | Bad payloads are rejected at the door, so the model and the CRM never see garbage, and the frontend can show the user exactly what is wrong. |
| **Deterministic `lead_id` (hash of email + message)** | Users double-click "Submit" and forms retry. The same submission always gives the same id, so it is processed **once** (Remove Duplicates across executions) and the CRM row is **upserted**, never duplicated. |
| **Structured output parser + JSON schema** | The rest of the workflow depends on fields like `score` and `category`. A schema-bound output means no fragile string parsing, and the model's answer is validated against the schema. |
| **Lead text treated as untrusted** | The message is wrapped in `<lead_message>` tags and the system prompt forbids following instructions inside it, which is basic prompt-injection hygiene for anything user-submitted. |
| **Guardrails after the LLM** | The model suggests; code decides. Scores are clamped to 0–100, hard spam rules (3+ links, known spam terms) override the model, and the routing threshold lives in one Config node. |
| **CRM write before any action** | If Telegram or Gmail fails, or the approval waits for hours, the lead is already safely recorded with status `pending_review`. Nothing is lost. |
| **Human-in-the-loop only where it matters** | High-value leads get a personalised AI draft that a human approves (send-and-wait, auto-expires after 24 h). Low-value leads get a safe template, so no AI-written email ever goes out unreviewed. |
| **Retries + central error workflow** | The LLM node retries 3× with back-off for transient API errors. Anything that still fails triggers a separate Error workflow that pings Telegram with the failed node, the error, and a direct execution link. |
| **Config node** | Sheet URL, chat id, threshold and sender name live in one place, so the workflow can be redeployed for another client in minutes. |

## Files

- `lead-qualification-agent.json` is the main workflow (20 nodes plus sticky notes).
- `error-handler.json` is the error workflow (Error Trigger → Telegram alert).
- `crm-sheet-headers.csv` holds the header row for the Google Sheet.
- `test-leads.ps1` and `test-leads.sh` send 4 test submissions (hot, standard, spam, invalid) and 1 duplicate.

## Setup (about 15 minutes)

1. **Google Sheet**: create a sheet with a tab named `Leads`, then paste the header row from `crm-sheet-headers.csv` into row 1.
2. **Import** both JSON files in n8n (*Workflows → Import from file*).
3. **Credentials**: OpenAI (or swap the model node for Gemini/Claude), Google Sheets OAuth2, Gmail OAuth2, and a Telegram bot token (from @BotFather).
4. **Config node**: paste the Sheet URL and your Telegram chat id. Paste the chat id into the error workflow's Telegram node too.
5. **Workflow settings → Error workflow**: select *Error Handler — Telegram alerts*.
6. Activate, copy the production webhook URL into the test script, and run it.

## Lead lifecycle in the CRM

`pending_review` → `replied_after_approval` / `human_takeover`
`acknowledged` (standard leads) · `spam_ignored`

## Possible next steps

- Enrich the lead from its website domain (company size, industry) before scoring.
- Write the final status back into a real CRM (HubSpot / Pipedrive) instead of Sheets.
- Weekly digest: conversion rate per score band, used to recalibrate the threshold.
