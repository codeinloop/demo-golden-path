// O owner aprova uma ação destrutiva. Use pelo scripts/aprovar.sh.
//   node src/aprovar.js OPS-4721 staging pagamentos
import os from "node:os";
import { approve, APPROVALS_FILE } from "./approvals.js";

const [ticket, env, team] = process.argv.slice(2);
if (!ticket || !env || !team || !/^[A-Z]+-\d+$/.test(ticket)) {
  console.error("uso: aprovar.sh <TICKET, ex.: OPS-4721> <dev|staging> <time>");
  process.exit(2);
}
const by = process.env.APPROVER || `owner:${os.userInfo().username}`;
approve({ ticket, action: "delete_environment", env, team, by });
console.log(`✅ ${ticket}: ${by} aprovou delete_environment em ${env}-${team} (vale 30 min, um uso)`);
console.log(`   registro: ${APPROVALS_FILE}`);
