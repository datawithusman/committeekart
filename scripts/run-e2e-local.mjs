import { spawnSync } from "node:child_process";
import { mkdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

const nodeRunner = process.execPath;
const supabaseCli = resolve("node_modules/supabase/dist/supabase.js");
const nextCli = resolve("node_modules/next/dist/bin/next");
const playwrightCli = resolve("node_modules/@playwright/test/cli.js");
const supabaseConfig = readFileSync(resolve("supabase/config.toml"), "utf8");
const projectId = /^project_id\s*=\s*"([^"]+)"/m.exec(supabaseConfig)?.[1];
const databaseTest = readFileSync(
  resolve("supabase/tests/0013_launch_hardening_foundation.test.sql"),
  "utf8"
);
const reconciliationFixture = readFileSync(
  resolve("supabase/tests/0015_production_reconciliation.fixture.sql"),
  "utf8"
);
const reconciliationTest = readFileSync(
  resolve("supabase/tests/0015_production_reconciliation.test.sql"),
  "utf8"
);
const unsafeReconciliationFixture = readFileSync(
  resolve("supabase/tests/0015_production_reconciliation.unsafe.sql"),
  "utf8"
);
const forwardedPlaywrightArgs = process.argv.slice(2);
const excludedServices = [
  "realtime",
  "storage-api",
  "imgproxy",
  "mailpit",
  "postgres-meta",
  "studio",
  "edge-runtime",
  "logflare",
  "vector",
  "supavisor",
].join(",");

const windowsCliTemp =
  process.platform === "win32" && process.env.LOCALAPPDATA
    ? resolve(
        process.env.LOCALAPPDATA,
        "Temp",
        "committeekart-supabase-cli"
      )
    : undefined;

if (windowsCliTemp) mkdirSync(windowsCliTemp, { recursive: true });

const supabaseCliEnvironment = {
  ...process.env,
  ...(windowsCliTemp
    ? { TEMP: windowsCliTemp, TMP: windowsCliTemp }
    : {}),
};

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: process.cwd(),
    stdio: "inherit",
    ...options,
  });

  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(`${command} ${args.join(" ")} exited with ${result.status}`);
  }
}

function capture(command, args) {
  const result = spawnSync(command, args, {
    cwd: process.cwd(),
    encoding: "utf8",
    env: supabaseCliEnvironment,
  });

  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(result.stderr || `${command} exited with ${result.status}`);
  }

  return result.stdout;
}

function expectCapturedFailure(command, args, expectedMessage) {
  const result = spawnSync(command, args, {
    cwd: process.cwd(),
    encoding: "utf8",
    env: supabaseCliEnvironment,
  });

  if (result.error) throw result.error;
  const combinedOutput = `${result.stdout || ""}\n${result.stderr || ""}`;
  if (result.status === 0 || !combinedOutput.includes(expectedMessage)) {
    throw new Error(
      `Expected command failure containing: ${expectedMessage}`
    );
  }
}

function isLocalStackRunning() {
  const result = spawnSync(
    nodeRunner,
    [supabaseCli, "status", "-o", "json"],
    {
      cwd: process.cwd(),
      stdio: "ignore",
      env: supabaseCliEnvironment,
    }
  );
  return result.status === 0;
}

function runDatabaseSql(sql) {
  run(
    "docker",
    [
      "exec",
      "-i",
      `supabase_db_${projectId}`,
      "psql",
      "-U",
      "postgres",
      "-d",
      "postgres",
      "-v",
      "ON_ERROR_STOP=1",
    ],
    { input: sql, stdio: ["pipe", "ignore", "inherit"] }
  );
}

function parseEnvironment(output) {
  const values = {};

  for (const line of output.split(/\r?\n/)) {
    const match = /^([A-Z0-9_]+)=(?:"([^"]*)"|(.*))$/.exec(line.trim());
    if (match) values[match[1]] = match[2] ?? match[3] ?? "";
  }

  return values;
}

if (isLocalStackRunning()) {
  console.error(
    "Refusing to reset an already-running local Supabase stack. " +
      "Stop it explicitly before running E2E tests so local development data is not deleted."
  );
  process.exit(1);
}

let ownsLocalStack = false;
let exitCode = 1;

try {
  ownsLocalStack = true;
  capture(nodeRunner, [supabaseCli, "start", "-x", excludedServices]);
  console.log("Disposable local Supabase stack started.");

  if (!projectId) {
    throw new Error("Supabase project_id is missing from supabase/config.toml.");
  }

  capture(
    nodeRunner,
    [
      supabaseCli,
      "db",
      "reset",
      "--local",
      "--version",
      "0014",
      "--no-seed",
      "--agent",
      "no",
    ]
  );

  runDatabaseSql(reconciliationFixture);
  runDatabaseSql(unsafeReconciliationFixture);
  expectCapturedFailure(
    nodeRunner,
    [supabaseCli, "migration", "up", "--local", "--agent", "no"],
    "a non-scheduled draw exists outside the valid range"
  );
  console.log("Unsafe reconciliation guard test passed.");

  capture(
    nodeRunner,
    [
      supabaseCli,
      "db",
      "reset",
      "--local",
      "--version",
      "0014",
      "--no-seed",
      "--agent",
      "no",
    ]
  );

  runDatabaseSql(reconciliationFixture);
  capture(nodeRunner, [
    supabaseCli,
    "migration",
    "up",
    "--local",
    "--agent",
    "no",
  ]);
  runDatabaseSql(reconciliationTest);
  console.log("Production reconciliation migration test passed.");

  capture(nodeRunner, [
    supabaseCli,
    "db",
    "lint",
    "--local",
    "--schema",
    "public",
    "--level",
    "warning",
    "--fail-on",
    "error",
    "--agent",
    "no",
  ]);
  console.log("Database function lint passed.");

  runDatabaseSql(databaseTest);
  console.log("Database integration test passed.");

  const localValues = parseEnvironment(
    capture(nodeRunner, [supabaseCli, "status", "-o", "env"])
  );
  const supabaseUrl = localValues.API_URL;
  const publishableKey = localValues.PUBLISHABLE_KEY || localValues.ANON_KEY;

  if (!supabaseUrl || !publishableKey) {
    throw new Error("Local Supabase URL or publishable key was not reported.");
  }

  const testEnvironment = {
    ...process.env,
    NEXT_PUBLIC_SUPABASE_URL: supabaseUrl,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: publishableKey,
    E2E_BASE_URL: "http://127.0.0.1:3000",
  };

  run(nodeRunner, [nextCli, "build"], { env: testEnvironment });
  run(
    nodeRunner,
    [playwrightCli, "test", ...forwardedPlaywrightArgs],
    { env: testEnvironment }
  );
  exitCode = 0;
} catch (error) {
  console.error(error instanceof Error ? error.message : error);
} finally {
  if (ownsLocalStack) {
    const cleanup = spawnSync(
      nodeRunner,
      [supabaseCli, "stop", "--no-backup"],
      {
        cwd: process.cwd(),
        stdio: "inherit",
        env: supabaseCliEnvironment,
      }
    );
    if (cleanup.status !== 0) exitCode = 1;
  }
}

process.exit(exitCode);
