-- V.A.Y.U. AI Image Studio Schema, Private Storage Bucket, and Strict Owner-Only RLS

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. image_generations table
CREATE TABLE IF NOT EXISTS public.image_generations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  prompt TEXT NOT NULL,
  negative_prompt TEXT,
  model TEXT NOT NULL,
  provider TEXT NOT NULL,
  operation_type TEXT NOT NULL CHECK (operation_type IN ('generate', 'edit', 'enhance', 'background')),
  image_path TEXT NOT NULL DEFAULT '',
  output_path TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'completed', 'failed')),
  aspect_ratio TEXT,
  error_message TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE INDEX IF NOT EXISTS idx_image_generations_user_created
  ON public.image_generations(user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_image_generations_user_op
  ON public.image_generations(user_id, operation_type, created_at DESC);

ALTER TABLE public.image_generations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "image_generations_select_own" ON public.image_generations;
CREATE POLICY "image_generations_select_own"
  ON public.image_generations
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "image_generations_insert_own" ON public.image_generations;
CREATE POLICY "image_generations_insert_own"
  ON public.image_generations
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "image_generations_update_own" ON public.image_generations;
CREATE POLICY "image_generations_update_own"
  ON public.image_generations
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "image_generations_delete_own" ON public.image_generations;
CREATE POLICY "image_generations_delete_own"
  ON public.image_generations
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- 2. Private Supabase Storage bucket: ai-images
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'ai-images',
  'ai-images',
  false,
  15728640,
  ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Owner-only Storage policies scoped to "{auth.uid()}/..."
DROP POLICY IF EXISTS "ai_images_select_own" ON storage.objects;
CREATE POLICY "ai_images_select_own"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'ai-images'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS "ai_images_insert_own" ON storage.objects;
CREATE POLICY "ai_images_insert_own"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'ai-images'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS "ai_images_update_own" ON storage.objects;
CREATE POLICY "ai_images_update_own"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'ai-images'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'ai-images'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS "ai_images_delete_own" ON storage.objects;
CREATE POLICY "ai_images_delete_own"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'ai-images'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
