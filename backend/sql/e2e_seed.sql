-- insert rows compatible with current audit_logs schema
INSERT INTO public.audit_logs (user_id, dataset, filters_hash, row_count, execution_ms, correlation_id, created_at) VALUES
  ('u1', 'ds1', 'h1', 10, 120.5, 'c1', now() - interval '2 minute'),
  ('u2', 'ds2', 'h2', 5, 80.0, 'c2', now() - interval '1 minute');
