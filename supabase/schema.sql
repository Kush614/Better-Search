-- Replace 768 with the NLEmbedding dimension on your machine.
-- You can check with: swift -e 'import NaturalLanguage; print(NLEmbedding.sentenceEmbedding(for: .english)!.dimension)'

create extension if not exists vector;

create table if not exists file_chunks (
  id uuid primary key default gen_random_uuid(),
  file_path text not null,
  chunk_index int not null,
  content text not null,
  content_hash text not null,
  embedding vector(768),
  inserted_at timestamptz not null default now()
);

create unique index if not exists file_chunks_hash_idx on file_chunks (content_hash);
create index if not exists file_chunks_embedding_idx on file_chunks using ivfflat (embedding vector_cosine_ops) with (lists = 100);

create or replace function match_file_chunks(
  query_embedding vector(768),
  match_threshold float,
  match_count int
)
returns table (
  id uuid,
  file_path text,
  chunk_index int,
  content text,
  similarity float
)
language sql stable as $$
  select
    id,
    file_path,
    chunk_index,
    content,
    1 - (embedding <=> query_embedding) as similarity
  from file_chunks
  where 1 - (embedding <=> query_embedding) > match_threshold
  order by embedding <=> query_embedding
  limit match_count;
$$;

alter table file_chunks enable row level security;

create policy "dev_read" on file_chunks
  for select
  using (true);

create policy "dev_insert" on file_chunks
  for insert
  with check (true);
