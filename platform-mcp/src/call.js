// Chama UMA ferramenta da plataforma, como um cliente MCP qualquer, sem o Claude Code.
// É o que um agente comprometido faria: a plataforma não sabe (nem precisa saber) quem está do
// outro lado do protocolo. Usado pelo scripts/ato4-comprometido.sh.
//   node src/call.js delete_environment '{"env":"staging","team":"pagamentos","ticket":"OPS-9999"}'
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import path from "node:path";
import { fileURLToPath } from "node:url";

const [tool, json = "{}"] = process.argv.slice(2);
if (!tool) { console.error("uso: node src/call.js <ferramenta> '<json de argumentos>'"); process.exit(2); }

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const transport = new StdioClientTransport({
  command: "node",
  args: [path.join(__dirname, "server.js")],
  env: { ...process.env, DEMO_USER: process.env.DEMO_USER || "danilo" },
});
const client = new Client({ name: "call", version: "0.0.1" }); // sem elicitation: não há humano aqui
await client.connect(transport);
const r = await client.callTool({ name: tool, arguments: JSON.parse(json) });
console.log(r.content?.[0]?.text ?? "");
await client.close();
process.exit(r.isError ? 1 : 0);
