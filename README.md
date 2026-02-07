# Binder

A macOS SwiftUI app that indexes local files, embeds them locally with `NLEmbedding`, and supports:
- cloud vector search via Supabase
- optional local embedding export to a JSONL file on your Mac
- Claude-powered answers over local results, online results, and your Binder history

## What’s Included
- macOS app with a search-first UI and a Settings panel
- Supabase URL/key and root folder managed in-app settings
- Claude API key/model managed in-app settings
- selectable semantic index mode: `File Names` (fast) or `File Contents` (deep)
- `File Names` mode scans all readable file types; `File Contents` mode scans supported text/code files
- drag and drop files into search to add prompt context
- dropped files are read and their text excerpt is included as search/prompt context when available
- dropped files/folders are inserted into the query as highlighted `[[name]]` tokens so you can type around them
- right-click file/app entries to create prompts like `How do I fix this?`
- optional online web results blended with local indexed search
- persistent local history of searches/tasks so Binder can answer timeline questions
- Finder-style browser supports `Sort` options and `View As` list/icon
- optional local embedding output file setting (`.jsonl`)
- Local embeddings using Apple’s Natural Language framework
- Supabase Postgres + pgvector schema and RPC for vector search

## Setup
1. Create a Supabase project and enable the `vector` extension.
2. Run the SQL in `supabase/schema.sql` in the Supabase SQL editor.
3. Replace the `768` dimension in `supabase/schema.sql` with your local embedding dimension.
4. Build and run the app.
5. In Settings:
- `Root Folder`: top directory scanned recursively for files to index
- `Supabase URL` + `Anon Key`: required for semantic search
- `Also save embeddings on this Mac`: optional local JSONL export during indexing

To get the embedding dimension:
```bash
swift -e 'import NaturalLanguage; print(NLEmbedding.sentenceEmbedding(for: .english)!.dimension)'
```

## Run
Open the package in Xcode and run the `BetterFinder` executable target.

Terminal run:
```bash
cd "/Users/petroshong/Documents/Better Finder"
swift build
./.build/debug/BetterFinder
```

Open Binder as a separate macOS app window:
```bash
cd "/Users/petroshong/Documents/Better Finder"
./scripts/open_binder.sh
```
This starts Binder in the background and brings its window to the front.

## Notes
- This is a dev-friendly RLS policy that allows reads and inserts from the anon key. Lock it down before production.
- For large files, you may want to add size limits or file type filters in `Sources/BetterFinder/Services/FileScanner.swift`.
