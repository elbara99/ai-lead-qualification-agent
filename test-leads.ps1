# Usage: .\test-leads.ps1 -Url "https://YOUR-N8N/webhook/lead-intake"
param([Parameter(Mandatory=$true)][string]$Url)

$leads = @(
  @{ name="Sarah Martin"; email="sarah@glowshop.example"; company="GlowShop"; website="glowshop.example"; budget="2000 USD";
     message="We run a Shopify store (3k orders/month). We want an AI agent that answers customer questions on WhatsApp and syncs orders to our CRM. We'd like it live within 3 weeks. Can we talk this week?" },
  @{ name="Karim"; email="karim@student.example"; message="Hi, I am curious how you use n8n. Do you have any tutorials for beginners?" },
  @{ name="Promo Bot"; email="promo@spam.example"; message="Cheap SEO backlinks and guest post offers http://a.example http://b.example http://c.example" },
  @{ name=""; email="not-an-email"; message="hi" }
)

foreach ($l in $leads) {
  try {
    $r = Invoke-RestMethod -Method Post -Uri $Url -ContentType "application/json" -Body ($l | ConvertTo-Json)
    Write-Host "OK  $($l.email) -> $($r | ConvertTo-Json -Compress)" -ForegroundColor Green
  } catch {
    Write-Host "ERR $($l.email) -> $($_.ErrorDetails.Message)" -ForegroundColor Yellow
  }
}

# Duplicate: the same lead again must NOT be processed twice
Invoke-RestMethod -Method Post -Uri $Url -ContentType "application/json" -Body ($leads[0] | ConvertTo-Json) | Out-Null
Write-Host "Sent duplicate of lead #1: check that only ONE execution reached the AI node." -ForegroundColor Cyan
