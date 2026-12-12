# Xoria art prompts

Dec 11, 2026 · @Mrithyunjay Jagannath Halinge

How to paint Xoria's concept art with free tools (MJ, 11 Dec 2026: free tools only). The land prompts live in one place, the Art bible tab of the Xoria design doc (section Land prompts), and a land with a land sheet has a fuller brief in its sheet's concept sketch line. This doc holds only how to run them and the few prompts that aren't there: the key art, the borders, the sky with Mirrow, villager sheets and marks.

## Which tool for which piece

| Piece | Tool | Why |
| --- | --- | --- |
| Key art, the sky with the giants and Mirrow, store art | ChatGPT free plan (GPT Image) | The best quality, and it takes reference pictures. About 2 images a day. OpenAI's terms give you the images and allow commercial use |
| The nine lands, borders, villager sheets, marks, textures | Z-Image-Turbo pooled across MJ's Mac, Kaggle and other free GPUs (see Pooling free GPUs) | Volume: several free runners at once, Apache 2.0 licence, and the art agent can script it with mflux and notebooks |
| Quick ideas before a real piece | Gemini free plan (Nano Banana 2) | Fast for trying layouts. Free images carry a visible AI mark and download at 1K, so they are never final art |

The two chats and the Draw Things app need a person at the keyboard; mflux on the Mac and the cloud notebooks can be scripted.

## Running Z-Image-Turbo

- **Setup:** on MJ's Mac (16 GB or more), either the free Draw Things app with Z-Image-Turbo picked from its model list, or mflux, which the art agent can script. For mflux, install uv, run `uv tool install --upgrade mflux`, then for example `mflux-generate-z-image-turbo --prompt "..." --width 1344 --height 768 --steps 9 --seed 42 -q 8 --output pine-wood.png`. Use `-q 8`, or `-q 4` if memory runs short, and close other apps while it runs. On Kaggle and Colab, a notebook with a T4 GPU running ComfyUI or diffusers does the same job; Pooling free GPUs below says which runner does what.
- **Settings:** 8 or 9 steps, guidance 0. There is no negative prompt, so say what you want instead of what you don't ("sharp focus", not "no blur").
- **Build every prompt the same way:** the Art bible's shared line and view words, then the piece's prompt, then the closing line below. Long, detailed prompts work best; raise the text limit to 1024 tokens if a prompt gets cut off. Don't shorten the shared line between pieces, because that is what keeps the nine lands one painted world.
- **Size:** about one megapixel: wide landscape for lands and borders, square for marks, tall for single villagers. Upscale the picked picture afterwards.
- **Keep the sketch's layout:** Z-Image-Turbo doesn't take reference pictures the way a chat does. Start from the sketch instead, as the input picture at about half strength (Draw Things and ComfyUI have a strength setting; `mflux-generate-z-image-turbo --help` lists mflux's input picture options), using the land's concept sketch from its board on the canvas's Lands tab, the sky sketch from the Layout sketches board, or the villager row from the land's board.
- **Match the key art:** keep the shared line word for word and reuse seeds that worked. Once about twenty pieces are approved, train a small style LoRA on them (with `mflux-train` on the Mac, or on Kaggle if that is too slow) and run it at 0.7 to 1.0, so later pieces match.
- **Batches:** four seeds per piece, pick one, then change a few words and rerun the same seed rather than starting over.

## Pooling free GPUs

Run Z-Image-Turbo on several free services at once, so the work never waits on one weekly limit (MJ, 11 Dec 2026). Every runner uses the same prompts, settings, seeds and closing line, and saves into the same folder names (lands, villagers, marks, borders, textures), so the pictures stay one set. Limits checked 11 Dec 2026; free tiers change, so check each one's own page before relying on it.

| Runner | Free allowance | Best for | Catch |
| --- | --- | --- | --- |
| MJ's Mac | No limit | The nine lands, and anything MJ wants to steer by hand in Draw Things | Ties up the Mac while it runs |
| Kaggle | About 30 GPU hours a week on two T4s, sessions up to 12 hours | Batches of villager sheets and marks, two pictures at once | Its terms for commercial projects still need checking |
| Google Colab free | One T4, with limits Google doesn't publish, sessions up to 12 hours | Overflow: borders and textures, with the same notebook as Kaggle | Can cut a session short when it's busy |
| Modal Starter | $30 of compute a month | Scripted runs by the art agent, and training the style LoRA | Use past $30 is billed, so check how it bills before starting |
| Lightning AI free | One-time starter credits for new accounts, roughly 50 to 80 GPU hours | One LoRA training run | Credits don't renew; the free Studio restarts every 4 hours |
| Cloudflare Workers AI free | 10,000 units a day, roughly 170 square pictures at 4 steps (my estimate) | Quick drafts and plain textures with FLUX.1 schnell (Apache 2.0) | A different model with a different look, so never final land art; stops at the daily limit instead of charging |

Left out: Hugging Face ZeroGPU (5 GPU minutes a day), Paperspace's free GPU (too old and small), SageMaker Studio Lab (closed to new users) and Databricks Free Edition (non-commercial use only).

**Who owns the pictures:** MJ, or no one. Z-Image-Turbo and FLUX.1 schnell are Apache 2.0 and claim nothing; OpenAI's terms give ChatGPT images to you; Modal's terms say outputs are the customer's; Google's terms say it won't claim content you generate, which covers Colab and Gemini. Kaggle's and Lightning AI's terms pages couldn't be read on 11 Dec 2026, so read both before using them.

## Running ChatGPT and Gemini

- **Paint the key art first, in ChatGPT.** Once MJ approves it, attach it as the style to match, along with the piece's sketch.
- **One picture at a time,** to stretch the free allowance, then refine with short edits ("more mist behind the trees", "make the fields brighter").
- **Size:** the widest landscape size offered.
- **Gemini only for ideas:** try a layout there, then paint the real piece in ChatGPT or Z-Image-Turbo.
- **Mood references:** attach one or two paintings from the Art bible's Public domain references beside the sketch, in ChatGPT or as a starting picture in Draw Things. Blend them; never copy one.
- **Check each pick** against the review list at the end before it goes to MJ.

## Closing line

Paste this last in every prompt, in all three tools. It says what to paint rather than what to avoid, because Z-Image-Turbo has no negative prompt.

```
A pure painting with every surface plain and unmarked, in an original style of its own. Pure cool blue and warm amber appear only in the two players' marks and the giants; the land keeps its own colours. The nine fields are open, flat and evenly lit, so the 3 by 3 grid reads at a glance. A gentle, friendly, peaceful mood.
```

## 1. Key art: the title screen

The one picture that sells the game. Paint it first, in ChatGPT.

```
A vast square world of nine lands, three by three, seen from high in the sky at a slant, at the edge of the clouds. Each land is a clearing split into nine flat fields by thin paths, like a small game board set into the landscape, and the borders between lands blend into each other: snow drifting into pine wood, scrap fences turning into hedges, waterfall spray turning into surf. Around the world, tall snowy peaks along the north rim and rolling hills fading into golden haze. In the sky above, two enormous gentle giants made of cloud lean over the world: one tinted cool blue, one tinted warm amber, soft and see-through, faces only suggested. The blue giant reaches down and a warm beam of light falls on one field in the centre land. A small dark storm cloud sits at the edge of the sky watching, with one blue and one amber glint for eyes. Tiny villagers on the paths look up. Leave calm sky across the top third for the logo, added later.
```

## 2. The nine lands and the whole world

Use each land's line from the Art bible's Land prompts, or the concept sketch line on its land sheet where it has one. Paint each land from the low drone view at a slant, with the nine fields in the middle of the picture, open and lit, darker shapes in front and mist behind.

## 3. Where two lands meet

Two close-ups of the Weave, for the design doc and the store page.

```
A close view of the border between a snowy ridge and a pine wood, following a small river. Snow and mist drift together across the water, pine needles dust the snow, and the two lands' colours blend in a soft painted band with no straight line. One field corner of each land is visible at the edges of the picture.
```

```
A close view of the border between the rust wastes and the village green. A fence of welded scrap slowly turns into a green hedge along its length, red dust gives way to grass, and a small villager is tying a flower to the last piece of scrap.
```

## 4. The villagers

Every land has four villagers, named and described on its board and, where it has one, its land sheet. Paint one sheet per villager with this frame, swapping in the description:

```
Character sheet of one small, round, knee-high villager from Xoria: [description]. Front, side and back views on a plain soft background, plus three small poses: cheering, pointing up at the sky, and asleep sitting down. Same simple body as the rest of the villagers, big head, face only suggested.
```

## 5. The sky: the giants and Mirrow (in ChatGPT)

```
The sky above Xoria at the edge of the clouds. Two enormous, gentle giants made of cloud rise from a bank of cumulus: Ixen the Blue, softly tinted cool blue, reaching one arm down so a warm beam of light falls through the clouds onto a field far below; and Olu the Amber, softly tinted warm amber, waiting with arms folded and a patient smile only suggested. Both are soft and partly see-through, so the sky shows through them. Between them, smaller and lower, sits Mirrow, the Watcher: a small, curious dark storm cloud with a faint flicker of lightning inside and one blue and one amber glint for eyes. Far below, a tiny field with villagers pointing up.
```

## 6. The marks

One square picture per land, both marks side by side, seen from straight above. Take the material from the Marks made of column in the Art bible's Nine flavours table, and the ground from the land's fields.

```
Top-down view of two large game marks laid on a flat patch of [ground]: a cross and a ring, each about as wide as a cottage, built from [material]. The cross is tinted cool blue, the ring warm amber, with a thin seam of that colour's light between the pieces. Clear, bold shapes that read instantly from above. Soft even light.
```

## Review list

Before a picture goes to MJ, it should pass all of these:

- **Fields read first:** squint at it. The nine fields are the clearest shape in the land.
- **No text or marks:** no letters, signs, signatures, watermarks or AI marks have crept in.
- **Colours kept:** no pure blue or amber in the land itself, only in marks and giants.
- **Same world:** set it beside the key art. It looks painted by the same hand.
- **Matches the sketch:** the layout follows the attached sketch, unless the change is clearly better and noted.
- **Gentle:** nothing grim, scary or hurt, and the villagers look friendly.

These paintings are concept art. The 3D models for the Godot build are made from them in Blender, as the Art bible describes.
