#!/usr/bin/env bash
# Usage: ./test-leads.sh https://YOUR-N8N/webhook/lead-intake
URL="$1"
post(){ curl -s -w "  [HTTP %{http_code}]\n" -X POST "$URL" -H 'Content-Type: application/json' -d "$1"; }
HOT='{"name":"Sarah Martin","email":"sarah@glowshop.example","company":"GlowShop","budget":"2000 USD","message":"We run a Shopify store (3k orders/month). We want an AI agent that answers customer questions on WhatsApp and syncs orders to our CRM. Live within 3 weeks. Can we talk this week?"}'
post "$HOT"
post '{"name":"Karim","email":"karim@student.example","message":"Hi, I am curious how you use n8n. Do you have any tutorials for beginners?"}'
post '{"name":"Promo Bot","email":"promo@spam.example","message":"Cheap SEO backlinks and guest post offers http://a.example http://b.example http://c.example"}'
post '{"name":"","email":"not-an-email","message":"hi"}'
post "$HOT"   # duplicate -> must be skipped
