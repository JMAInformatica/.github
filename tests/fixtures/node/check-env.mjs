// Autoteste do ci-node.yml: confere o env e, com Postgres, as variáveis geradas.
const fail = (msg) => {
  console.error(msg);
  process.exit(1);
};

if (process.env.FIXTURE_FLAG !== "ok") fail("FIXTURE_FLAG não chegou ao script");

if (process.env.EXPECT_POSTGRES === "true") {
  const url = process.env.DATABASE_URL ?? "";
  if (!/^postgresql:\/\/jma_ci:[^@]+@localhost:\d+\/fixture_db$/.test(url)) fail(`DATABASE_URL inesperada: ${url}`);
  const npgsql = process.env.FIXTURE_PG ?? "";
  if (!npgsql.startsWith("Host=localhost;Port=") || !npgsql.includes("Database=fixture_db")) fail("FIXTURE_PG inesperada");
  if (process.env.FIXTURE_PORT !== process.env.PGPORT) fail("placeholder ${PGPORT} não foi trocado");
} else if (process.env.DATABASE_URL) {
  fail("DATABASE_URL definida sem postgres");
}
console.log("ambiente ok");
