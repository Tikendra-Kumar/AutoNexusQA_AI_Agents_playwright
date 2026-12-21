const { Type } = require('@google/genai');
const inspectWebPage = require('./inspectWebPage');
const saveFile = require('./saveFile');
const runPlaywrightTest = require('./runPlaywrightTest');

// 1) What Gemini sees: tool names, descriptions and inputs.
const functionDeclarations = [
  {
    name: 'inspectWebPage',
    description: 'Open a URL in a real browser and return its interactive elements (buttons, inputs, links, forms).',
    parameters: {
      type: Type.OBJECT,
      properties: { url: { type: Type.STRING, description: 'Full page URL' } },
      required: ['url'],
    },
  },
  {
    name: 'saveFile',
    description: 'Save a file. Allowed: generated-tests/*.spec.js, reports/*, bug_report.md.',
    parameters: {
      type: Type.OBJECT,
      properties: {
        filePath: { type: Type.STRING, description: 'e.g. generated-tests/login.spec.js' },
        content: { type: Type.STRING, description: 'Full file content' },
      },
      required: ['filePath', 'content'],
    },
  },
  {
    name: 'runPlaywrightTest',
    description: 'Run one Playwright test file from generated-tests/ and return pass/fail with output.',
    parameters: {
      type: Type.OBJECT,
      properties: { filePath: { type: Type.STRING, description: 'e.g. generated-tests/login.spec.js' } },
      required: ['filePath'],
    },
  },
];

// 2) What actually runs when Gemini asks for a tool.
const toolFunctions = { inspectWebPage, saveFile, runPlaywrightTest };

module.exports = { functionDeclarations, toolFunctions };
