// One optional, billable guest-line audition. No microphone, game connection or
// bank writes. Run with Node 24+ after npm ci. By default this stays offline.
//
//   node tools/audio/openai-sample.mjs --dry-run
//   node tools/audio/openai-sample.mjs --generate --voice cedar
//
// Only --generate reads OPENAI_API_KEY. Never put a key in client assets.
// https://developers.openai.com/api/docs/models/gpt-realtime-2.1-mini
// https://developers.openai.com/api/docs/guides/voice-latency-cost?voice-api=realtime
// https://developers.openai.com/api/docs/guides/realtime-conversations
import { mkdir, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const model = "gpt-realtime-2.1-mini";
const voices = ["marin", "cedar", "alloy", "ash", "ballad", "coral", "echo", "sage", "shimmer", "verse"];
const line = "I'll have the house burger with fries, please.";
const rate = 24_000;
const directory = new URL("../../run/voice/", import.meta.url);

// USD per million tokens as of 2026-12-14. This single turn uses text input.
// About 20 output audio tokens per second, plus transcript and token overhead.
const prices = { input: .60, cached: .06, text: 2.40, audio: 20 };
function estimate(usage) {
  const cached = usage?.input_token_details?.cached_tokens ?? 0;
  const audio = usage?.output_token_details?.audio_tokens;
  if (![usage?.input_tokens, usage?.output_tokens, cached, audio].every(Number.isInteger)) return null;
  return ((usage.input_tokens - cached) * prices.input + cached * prices.cached
    + (usage.output_tokens - audio) * prices.text + audio * prices.audio) / 1e6;
}

function request(voice) {
  return {
    type: "response.create",
    response: {
      conversation: "none",
      instructions: "Perform the user's line verbatim as a friendly guest ordering at a busy diner. " +
        "Use a warm, natural conversational pace. Speak only the supplied line, with no introduction or reply.",
      input: [{ type: "message", role: "user", content: [{ type: "input_text", text: line }] }],
      output_modalities: ["audio"],
      audio: { output: { voice, format: { type: "audio/pcm", rate } } },
      max_output_tokens: 256,
    },
  };
}

function wav(pcm) {
  if (!pcm.length || pcm.length % 2 || !pcm.some(byte => byte !== 0)) throw Error("Empty or invalid PCM audio.");
  const header = Buffer.alloc(44);
  header.write("RIFF");
  header.writeUInt32LE(36 + pcm.length, 4);
  header.write("WAVEfmt ", 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); // PCM, one channel, 16-bit little-endian samples.
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(rate, 24);
  header.writeUInt32LE(rate * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write("data", 36);
  header.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([header, pcm]);
}

function receive(socket, event) {
  return new Promise((resolve, reject) => {
    const chunks = [], transcripts = [];
    const timer = setTimeout(() => finish(Error("Voice request timed out.")), 30_000);
    let sent = false, done = false;
    function finish(error, result) {
      if (done) return;
      done = true;
      clearTimeout(timer);
      if (error) {
        socket.terminate();
        reject(error);
      } else {
        socket.close();
        resolve(result);
      }
    }
    socket.on("error", () => finish(Error("Realtime connection failed. Check API access and network.")));
    socket.on("close", () => finish(Error("Realtime disconnected before the response completed.")));
    socket.on("message", data => {
      if (done) return;
      try {
        const msg = JSON.parse(data.toString());
        if (msg.type === "error") throw Error(`Realtime rejected the request (${msg.error?.code ?? "unknown"}).`);
        if (msg.type === "session.created" && !sent) {
          sent = true;
          socket.send(JSON.stringify(event));
        }
        if (msg.type === "response.output_audio.delta") chunks.push(Buffer.from(msg.delta, "base64"));
        if (msg.type === "response.output_audio_transcript.done") transcripts.push(msg.transcript);
        if (msg.type === "response.done") {
          const { status, status_details, usage, output } = msg.response;
          const transcript = transcripts.join(" ") || (output ?? []).flatMap(item => item.content ?? [])
            .map(part => part.transcript).filter(Boolean).join(" ");
          console.log(JSON.stringify({ transcript, usage, estimatedUsd: estimate(usage) }));
          if (status !== "completed") throw Error(`Response ${status} (${status_details?.reason ?? "no reason given"}).`);
          const words = value => value.toLowerCase().replace(/['’]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
          if (words(transcript) !== words(line)) throw Error("Transcript missing or different from the script. No WAV saved.");
          finish(null, wav(Buffer.concat(chunks)));
        }
      } catch (error) {
        finish(error);
      }
    });
  });
}

async function main() {
  const { values } = parseArgs({ options: {
    "dry-run": { type: "boolean" }, generate: { type: "boolean" },
    voice: { type: "string", default: "marin" }, help: { type: "boolean", short: "h" },
  } });
  if (values.help) {
    console.log("node tools/audio/openai-sample.mjs [--dry-run | --generate] [--voice NAME]");
    console.log("Voices: " + voices.join(", "));
    console.log("Default is offline. --generate uses OPENAI_API_KEY for one paid request and saves a WAV in run/voice.");
    return;
  }
  if (values.generate && values["dry-run"]) throw Error("Choose either --dry-run or --generate.");
  if (!voices.includes(values.voice)) throw Error("Unknown voice. See --help.");
  const event = request(values.voice);
  console.log(`${model} · ${values.voice} · AI-generated voice sample · "${line}"`);
  console.log("Estimated audio output $0.0004/sec ($0.024/min) plus text tokens. Each new take may incur charges.");
  if (!values.generate) {
    console.log("Dry run. No network, charge or file output.");
    console.log(JSON.stringify(event, null, 2));
    return;
  }
  const key = process.env.OPENAI_API_KEY;
  if (!key?.trim()) throw Error("Set OPENAI_API_KEY in your local environment before using --generate.");
  const { default: WebSocket } = await import("ws");
  await mkdir(directory, { recursive: true });
  const socket = new WebSocket(`wss://api.openai.com/v1/realtime?model=${model}`, {
    headers: { Authorization: "Bearer " + key.trim() }, handshakeTimeout: 10_000,
  });
  const audio = await receive(socket, event);
  const path = new URL(`openai-sample-${values.voice}-${Date.now()}.wav`, directory);
  await writeFile(path, audio, { flag: "wx" });
  console.log(`Saved ${fileURLToPath(path)}. Listen for pronunciation and timing before using this AI-generated take.`);
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
