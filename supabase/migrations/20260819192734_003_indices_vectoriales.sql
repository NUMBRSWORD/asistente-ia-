-- HNSW: mejor balance velocidad/precisión para búsquedas semánticas en producción
create index idx_memoria_embedding_hnsw
  on asistente.memoria_episodica
  using hnsw (embedding extensions.vector_cosine_ops);

create index idx_vault_embedding_hnsw
  on asistente.vault_embeddings
  using hnsw (embedding extensions.vector_cosine_ops);
