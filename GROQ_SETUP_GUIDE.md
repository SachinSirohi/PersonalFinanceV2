# 🚀 Groq Setup Guide for FinPulse

## What is Groq?

Groq provides **lightning-fast LLM inference** at affordable prices using their custom LPU (Language Processing Unit) hardware. They offer OpenAI-compatible APIs with models like Llama 3.3 70B that are significantly faster than traditional cloud providers.

### Why Use Groq?

✅ **Blazing Fast**: 5-10x faster inference than typical cloud providers  
✅ **Affordable**: Competitive pricing, often cheaper than OpenAI/Claude  
✅ **OpenAI Compatible**: Drop-in replacement for OpenAI API  
✅ **Open Source Models**: Access to Llama, Mixtral, Gemma, and more  
✅ **High Quality**: 70B parameter models with excellent reasoning  

---

## 🔑 Getting Your Groq API Key

1. **Sign up** at [https://console.groq.com/](https://console.groq.com/)
2. Navigate to **API Keys** section
3. Click **"Create API Key"**
4. Copy your key (format: `gsk_...`)

**Note**: Keep your API key secure. Never share it publicly.

---

## 📱 Setting Up Groq in FinPulse

### Option 1: During First-Time Setup (Onboarding)

1. Launch the **FinPulse** app
2. Follow the onboarding steps until you reach **"Choose AI Provider"**
3. Select **"Groq (Lightning Fast)"**
4. On the configuration screen:
   - **API Key**: Paste your Groq API key (`gsk_...`)
   - **Base URL**: Pre-filled as `https://api.groq.com/openai/v1`
   - **Model**: Pre-filled with `llama-3.3-70b-versatile` (recommended)
5. Tap **"Verify and continue"**
6. Complete remaining setup steps

### Option 2: Switching to Groq (Existing Users)

1. Open the **FinPulse** app
2. Go to **Settings** (bottom navigation)
3. Scroll to **"AI & Analysis"** section
4. Tap **"AI Provider"**
5. Select **"Groq (Lightning Fast)"**
6. Enter your configuration (same as above)
7. Tap **"Verify and continue"**

### Option 3: Reset and Reconfigure

1. Open **Settings**
2. Scroll to **"Advanced"** section
3. Tap **"Reset onboarding"**
4. Confirm the reset
5. Follow Option 1 above

---

## 🎯 Available Groq Models

FinPulse supports all Groq models. Here are the recommended ones:

| Model | Description | Best For |
|-------|-------------|----------|
| **llama-3.3-70b-versatile** | Latest Llama 3.3 70B (default) | General analysis, best quality |
| **llama-3.1-70b-versatile** | Llama 3.1 70B | High-quality analysis |
| **llama-3.1-8b-instant** | Faster, smaller model | Quick analysis, lower cost |
| **mixtral-8x7b-32768** | Mixtral 8x7B | Long context (32k tokens) |
| **gemma2-9b-it** | Google Gemma 9B | Efficient, good balance |

**To change model**: 
1. Go to Settings → AI Provider
2. Tap "Advanced"
3. Change the model name
4. Verify again

---

## 🔧 Your Sample API Request (cURL)

Your provided cURL command:

```bash
curl https://api.groq.com/openai/v1/chat/completions -s \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $GROQ_API_KEY" \
  -d '{
    "model": "llama-3.3-70b-versatile",
    "messages": [{
        "role": "user",
        "content": "Explain the importance of fast language models"
    }]
  }'
```

**FinPulse handles this automatically!** When you configure Groq in the app:
- Base URL: `https://api.groq.com/openai/v1`
- API Key: Your `GROQ_API_KEY`
- Model: `llama-3.3-70b-versatile`

The app will make identical API calls for all financial analysis.

---

## 📊 How FinPulse Uses Your AI Provider

Once configured, FinPulse will use Groq for:

1. **Bank Statement Analysis**: Extracting and categorizing transactions
2. **Spending Insights**: Identifying patterns and trends
3. **Budget Recommendations**: Suggesting optimal budget allocations
4. **Financial Summaries**: Generating readable reports

All your financial data is:
- ✅ **Masked for PII** (before sending to AI)
- ✅ **Processed via secure HTTPS**
- ✅ **Never stored by Groq** (per their privacy policy)
- ✅ **Logged locally** (for debugging, view in Settings → Debug Logs)

---

## 🐛 Troubleshooting

### "Invalid API key" Error
- Double-check your API key from [Groq Console](https://console.groq.com/keys)
- Ensure it starts with `gsk_`
- Try creating a new key

### "Rate limit exceeded" Error
- Wait a few seconds and try again
- Check your Groq quota at [console.groq.com](https://console.groq.com/)
- Consider upgrading your Groq plan

### "Model not found" Error
- Verify the model name is correct (case-sensitive)
- Try using the default: `llama-3.3-70b-versatile`
- Check [Groq Documentation](https://console.groq.com/docs/models) for available models

### Connection Issues
- Check your internet connection
- Verify base URL is: `https://api.groq.com/openai/v1`
- Try again in a few moments

---

## 💡 Advanced Configuration

### Custom Headers (Optional)
If you need custom headers (e.g., for proxy/gateway):

1. Go to Settings → AI Provider
2. Tap "Advanced"
3. Add custom headers in JSON format:
   ```json
   {
     "X-Custom-Header": "value",
     "X-Organization": "your-org"
   }
   ```

### Base URL (Usually Not Changed)
The default `https://api.groq.com/openai/v1` should work for 99% of users. Only change if:
- Using a Groq proxy/gateway
- Self-hosting a Groq-compatible API

---

## 📚 Additional Resources

- **Groq Console**: [https://console.groq.com/](https://console.groq.com/)
- **API Documentation**: [https://console.groq.com/docs](https://console.groq.com/docs)
- **Pricing**: [https://groq.com/pricing/](https://groq.com/pricing/)
- **Models Overview**: [https://console.groq.com/docs/models](https://console.groq.com/docs/models)

---

## 🎉 You're All Set!

Once configured, FinPulse will use Groq's lightning-fast inference for all your financial analysis. You should notice:

- ⚡ **Faster analysis** (typically 2-5 seconds)
- 💰 **Lower costs** (compared to OpenAI/Claude)
- 📊 **Same quality** insights and categorization

Enjoy your supercharged financial insights! 🚀

---

**Last Updated**: 2026-02-07  
**FinPulse Version**: 1.0.0+7 (with Groq support)
