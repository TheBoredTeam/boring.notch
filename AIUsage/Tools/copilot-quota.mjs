import { CopilotClient, RuntimeConnection } from "@microsoft/copilot-sdk";

const numeric = (value) => {
  const number = typeof value === "bigint" ? Number(value) : value;
  return Number.isFinite(number) ? number : undefined;
};

let client;
let result;
try {
  client = new CopilotClient({
    mode: "coding-agent",
    runtime: RuntimeConnection.forSpawnedStdio({ path: process.argv[2] }),
    github: { useLoggedInUser: true },
    observability: { logLevel: "error" },
  });
  await client.start();
  const status = await client.getAuthStatus();
  if (!status.isAuthenticated) {
    result = { issue: "signIn" };
  } else {
    const { quotaSnapshots } = await client.rpc.account.getQuota({});
    const quotas = {};
    for (const key of ["premium_interactions", "chat", "completions"]) {
      const bucket = quotaSnapshots?.[key];
      if (!bucket) continue;
      quotas[key] = {
        isUnlimitedEntitlement: bucket.isUnlimitedEntitlement,
        entitlementRequests: numeric(bucket.entitlementRequests),
        remainingPercentage: numeric(bucket.remainingPercentage),
        resetDate: bucket.resetDate,
      };
    }
    result = { quotas };
  }
} catch {
  result = { issue: "unavailable" };
}
process.stdout.write(JSON.stringify({ id: 1, result }) + "\n");
await client?.stop().catch(() => {});
