require('dotenv').config();
const { GoogleGenAI } = require('@google/genai');
const systemPrompt = require('./prompt');
const { functionDeclarations, toolFunctions } = require('./tools');

const MODEL = process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite';
const MAX_STEPS = 15; // safety limit so the loop can never run forever

// Gives every testing task its own id, so each task gets its own bug report file.
function startRun(task) {
  const url = ((task.match(/https?:\/\/[^\s]+/) || [''])[0]).replace(/[.,;)]+$/, '');
  let label = 'task';
  try { label = new URL(url).hostname.replace(/^www\./, '').replace(/\./g, '-'); } catch (e) {}
  const stamp = new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-');
  process.env.AUTOQA_RUN_ID = stamp + '_' + label;
  process.env.AUTOQA_TASK = task;
}

// emit() lets the caller (terminal or web UI) see what the agent is doing.
async function runAgent(task, emit = () => {}) {
  if (!process.env.GEMINI_API_KEY) {
    throw new Error('Missing GEMINI_API_KEY. Add it to your .env file.');
  }
  startRun(task);
  const ai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY });
  const contents = [{ role: 'user', parts: [{ text: task }] }];

  for (let step = 1; step <= MAX_STEPS; step++) {
    emit({ type: 'thinking', step });
    const response = await ai.models.generateContent({
      model: MODEL,
      contents,
      config: {
        systemInstruction: systemPrompt,
        tools: [{ functionDeclarations }],
      },
    });

    // Keep Gemini's reply in the history.
    contents.push(response.candidates[0].content);

    const calls = response.functionCalls || [];

    // No tool calls: Gemini is done.
    if (calls.length === 0) {
      emit({ type: 'summary', text: response.text });
      return response.text;
    }

    // Run every tool Gemini asked for and send the results back.
    const resultParts = [];
    for (const call of calls) {
      emit({ type: 'tool', step, name: call.name, args: call.args });

      let result;
      try {
        result = await toolFunctions[call.name](call.args);
      } catch (err) {
        result = { error: err.message };
      }
      emit({ type: 'tool_result', name: call.name, result });
      resultParts.push({
        functionResponse: { name: call.name, response: { output: result } },
      });
    }
    contents.push({ role: 'user', parts: resultParts });
  }

  const msg = 'Stopped: reached the maximum number of steps.';
  emit({ type: 'summary', text: msg });
  return msg;
}

module.exports = { runAgent };

// Terminal mode: node src/agent.js "your task"
if (require.main === module) {
  const task = process.argv.slice(2).join(' ');
  if (!task) {
    console.log('Usage: node src/agent.js "Test the login page at https://www.saucedemo.com"');
    process.exit(1);
  }
  runAgent(task, (e) => {
    if (e.type === 'tool') console.log(`[step ${e.step}] ${e.name}`, JSON.stringify(e.args).slice(0, 120));
    if (e.type === 'summary') console.log('\n=== SUMMARY ===\n' + e.text);
  }).catch((err) => {
    console.error('Agent failed:', err.message);
    process.exitCode = 1;
  });
}