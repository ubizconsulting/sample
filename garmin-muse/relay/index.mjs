import { createRelay } from "./relay.mjs";

const { WATCH_TOKEN, MUSE_TOKEN, PUBLIC_URL, DATA_FILE = "./data.json", PORT = "8787" } = process.env;
createRelay({
  watchToken: WATCH_TOKEN,
  museToken: MUSE_TOKEN,
  publicUrl: PUBLIC_URL,
  dataFile: DATA_FILE,
}).listen(Number(PORT), () => console.log(`relay listening on :${PORT}`));
