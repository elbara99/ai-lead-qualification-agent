# AI Lead Qualification & Reply Agent (n8n)

A production-style n8n system that turns raw website contact-form submissions into qualified, routed, CRM-tracked leads. Gemini qualifies each lead and drafts a reply, deterministic code makes the final routing decisions, and a human approves every AI-written email before it goes out.

Built and tested end to end on self-hosted n8n (Docker).

```
Website form ──POST──▶ Webhook ─▶ Validate & normalise ─▶ 202 / 400
                                          │
                                          ▼
                          Skip duplicates (lead_id seen before?)
                                          │
                                          ▼
                 Gemini qualification (strict JSON schema, 3 retries)
                                          │
                                          ▼
                 Deterministic guardrails (clamp, spam rules, routing)
                                          │
                                          ▼
                    n8n Data Table CRM upsert (keyed on lead_id)
                                          │
              ┌───────────────────────────┼───────────────────────┐
             hot                       standard                  spam
              │                           │                        │
  Telegram alert + AI draft      Template acknowledgement      logged only
  status = pending_review             (SMTP email)
              │
   reviewer sets status = approved
              │
  ┌───────────▼────────────────────────────┐
  │ Approved Replies Sender (every minute) │
  │ send AI reply ─▶ status = replied      │
  └────────────────────────────────────────┘

Any failure in any workflow ─▶ Error workflow ─▶ Telegram alert with execution link
```

## Example run (real test)

| Lead | AI category | Score | Route | Final status |
|---|---|---|---|---|
| Shopify store, WhatsApp agent + CRM sync, 2,000 USD, 3 weeks | sales | 95 | hot | `replied_after_approval` |
| Student asking for n8n tutorials | support | 5 | standard | `acknowledged` |
| SEO backlinks offer with 3 links | spam | 0 | spam | `spam_ignored` |
| Empty name, invalid email | n/a | n/a | rejected with HTTP 400 | n/a |
| Same hot lead submitted twice | n/a | n/a | skipped as duplicate | n/a |

## Why it is built this way

| Decision | Why |
|---|---|
| **Respond 202 before calling the AI** | The website never waits on an LLM or times out. The form gets an instant `lead_id`, and the heavy work continues asynchronously. |
| **Validation in code, 400 with reasons** | Bad payloads are rejected at the door, so the model and the CRM never see garbage, and the frontend can show the user what is wrong. |
| **Deterministic `lead_id` (FNV-1a hash of email + message)** | Users double-click "Submit" and forms retry. The same submission always gives the same id: it is processed once (Remove Duplicates across executions) and the CRM row is upserted, never duplicated. |
| **Structured output parser + JSON schema** | Downstream logic depends on `score` and `category`. Schema-bound output means no fragile string parsing. |
| **Lead text treated as untrusted** | The message is wrapped in `<lead_message>` tags and the system prompt forbids following instructions inside it (prompt-injection hygiene). |
| **Guardrails after the LLM** | The model suggests and code decides. Scores are clamped to 0–100, hard spam rules override the model, and the threshold lives in one Config node. |
| **CRM write before any action** | If Telegram or email fails, the lead is already safely recorded. Nothing is lost. |
| **Approval as a queue, not a paused execution** | A hot lead's status becomes `pending_review`. A reviewer sets it to `approved`, and a scheduled workflow sends the reply. No execution sits waiting for hours, approvals survive restarts, and it works without exposing n8n to the internet. |
| **No unreviewed AI email** | Hot leads get a personalised AI draft that a human approves. Standard leads get a fixed template. |
| **Retries + central error workflow** | The LLM node retries 3× for transient API errors. Anything that still fails triggers an Error workflow that sends a Telegram alert with the failed node, the error and an execution link. |
| **Telegram-safe formatting** | AI text is sanitised before it goes to Telegram, so Markdown characters in a draft cannot break the alert. |
| **Config node** | Chat id, threshold, sender name and email live in one place, so the system can be redeployed for another client in minutes. |

## Files

- `lead-qualification-agent.json`: intake → validation → AI qualification → CRM → routing.
- `approved-replies-sender.json`: scheduled queue worker that sends approved AI replies.
- `error-handler.json`: Error Trigger → Telegram alert.
- `crm-sheet-headers.csv`: the CRM columns (Data Table schema).
- `test-leads.ps1` / `test-leads.sh`: send hot, standard, spam and invalid leads, plus a duplicate.

## Setup (about 10 minutes)

1. Import the three JSON files into n8n.
2. Create a Data Table named `Leads CRM` with the columns from `crm-sheet-headers.csv` (`score` as number, the rest as string), and select it in the three Data Table nodes.
3. Credentials: Google Gemini API key, SMTP (for Gmail, use an App Password), and a Telegram bot token.
4. In **Config**, set your Telegram chat id, sender name and email. Set the chat id in the error workflow too.
5. In both main workflows, go to Settings → Error workflow and select *Error Handler — Telegram alerts*.
6. Activate all three and run `test-leads.ps1 -Url http://localhost:5678/webhook/lead-intake`.

## Stack

n8n (self-hosted, Docker) · Google Gemini · n8n Data Tables · Telegram Bot API · SMTP

## Possible next steps

- Enrich the lead from its website domain (company size, industry) before scoring.
- Sync the CRM to HubSpot / Pipedrive.
- Weekly digest of conversion rate per score band, used to recalibrate the threshold.
