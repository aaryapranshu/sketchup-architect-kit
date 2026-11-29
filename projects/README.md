# Projects

One folder per project. Everything in here except this file stays on your machine (it's git-ignored),
so client drawings are never committed.

```
projects/<project>/
  input/      drawings (DWG/DXF), sections, elevations, sketches, reference images
  plans/      <storey>.json, the reviewed plan of each storey, so a rebuild is one call
  output/     captures, scene images, drawing sets, exports
  backups/    .skp copies made before big steps
  notes.md    heights table, layer mapping, decisions, open questions, what's done
```

Start one by telling Claude: "New project <name>", then drop the drawings into `input/`.
