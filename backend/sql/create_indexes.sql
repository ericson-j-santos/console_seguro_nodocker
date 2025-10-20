-- Recommended indexes to support ORDER BY and efficient keyset pagination
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON public.audit_logs (created_at DESC, id DESC);
-- id is primary key already, but keep index for clarity
-- For JSONB payload queries, a GIN index may help (uncomment if you query payload keys):
-- CREATE INDEX IF NOT EXISTS idx_audit_logs_payload_gin ON public.audit_logs USING gin (payload);
