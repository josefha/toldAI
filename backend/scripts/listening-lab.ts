import { readFile, writeFile } from "node:fs/promises";
import { createHash } from "node:crypto";
import { readConfig } from "../src/config.js";
import { Providers } from "../src/providers.js";
import { deliveryBlocks, directedText } from "../src/delivery.js";

const stories = [
  {
    title: "Where does a search go?", art: "technology",
    paragraphs: [
      "You type a few words into a search box. By the time you lift your fingers, the results are there.",
      "Did the search engine just read the whole internet?",
      "Most of that work happened before you asked. Small programs called crawlers follow links, visiting pages and bringing back copies. A search engine uses those copies to build an index.",
      "Think of the index at the back of a book. Look up a word, and it tells you which pages to turn to.",
      "That’s why you can get an answer so quickly. And why a page that changed five minutes ago might still look a little different in the results."
    ],
    direction: ["", "[curious]", "", "[warmly]", "[thoughtful]"]
  },
  {
    title: "The quiet after snowfall", art: "planet",
    paragraphs: [
      "Have you ever stepped outside after a night of snow, and noticed the sound of your own boots?",
      "Everything else seems to have turned down a little.",
      "Fresh snow is full of tiny pockets of air. As sound travels into those spaces, some of its energy turns into heat. Less sound bounces back to you.",
      "But give it a few days. The snow packs down. A hard crust can form, and that surface reflects more sound.",
      "Same street. Same boots. A very different walk home."
    ],
    direction: ["[curious]", "", "", "", "[warmly]"]
  },
  {
    title: "A day longer than a year", art: "daily",
    paragraphs: [
      "Picture a birthday on Venus. By your next birthday, the planet still won’t have finished turning around once.",
      "That sounds backwards, doesn’t it?",
      "A year measures a trip around the Sun. A rotation measures a turn on the planet’s own axis. On Earth, we squeeze hundreds of turns into a single trip.",
      "Venus takes about two hundred and twenty-five Earth days to go around the Sun. One full turn takes about two hundred and forty-three.",
      "There’s a catch, though. If you’re counting from sunrise to sunrise, that’s a different clock. Venus spins backwards as it moves along its orbit, so the Sun comes back into view much sooner."
    ],
    direction: ["", "[curious]", "", "[thoughtful]", ""]
  }
];
const folder = new URL("../../ios/Told/Resources/ListeningLab/", import.meta.url);
const config = readConfig();
const provider = new Providers(config);
const model = process.env.LAB_MODEL ?? "eleven_v4";
const voice = process.env.LAB_VOICE_LABEL ?? "Eryn";
const manifest = [];
for (const [index, story] of stories.entries()) {
  const transcript = story.paragraphs.join("\n\n");
  const clips = [];
  for (const variant of ["A", "B"]) {
    const text = variant === "A"
      ? directedText(deliveryBlocks(transcript), story.paragraphs.map(() => "calm"))
      : story.paragraphs.map((p, i) => [story.direction[i], p].filter(Boolean).join(" ")).join("\n\n");
    const id = createHash("sha256").update(JSON.stringify([model,config.ELEVENLABS_VOICE_ID,text])).digest("hex").slice(0,12);
    const file = 'story-' + index + '-' + variant + '-' + id + '.mp3';
    const metadata = new URL(file + ".json", folder);
    const path = new URL(file, folder);
    let clip;
    try {
      clip = JSON.parse(await readFile(metadata, "utf8"));
      if (!(await readFile(path)).length) throw Error("Missing audio");
    } catch {
      const start = performance.now();
      const {audio,duration} = await provider.speech(text, model, AbortSignal.timeout(90000));
      clip = { file, duration, seconds: (performance.now() - start) / 1000 };
      await writeFile(path, audio);
      await writeFile(metadata, JSON.stringify(clip));
    }
    clips.push(clip);
  }
  manifest.push({title:story.title, art:story.art, transcript, clips, model, voice});
}
await writeFile(new URL("stories.json",folder), JSON.stringify(manifest,null,2)+"\n");
