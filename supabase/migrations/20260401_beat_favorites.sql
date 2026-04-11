-- ============================================================================
-- Beat Favorites — User favorites/cart for the beat marketplace
-- ============================================================================
-- Allows authenticated users to save beats they like (swipe right).
-- Each user can only favorite a beat once (UNIQUE constraint).
-- ============================================================================

CREATE TABLE beat_favorites (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  beat_id UUID NOT NULL REFERENCES beats(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(user_id, beat_id)
);

-- Index for fast lookups by user
CREATE INDEX idx_beat_favorites_user ON beat_favorites (user_id, created_at DESC);

-- ============================================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================================

ALTER TABLE beat_favorites ENABLE ROW LEVEL SECURITY;

-- Users can view their own favorites
CREATE POLICY "Users can view own favorites"
  ON beat_favorites FOR SELECT
  USING (auth.uid() = user_id);

-- Users can add favorites
CREATE POLICY "Users can add favorites"
  ON beat_favorites FOR INSERT
  WITH CHECK (auth.uid() = user_id);

-- Users can remove favorites
CREATE POLICY "Users can remove favorites"
  ON beat_favorites FOR DELETE
  USING (auth.uid() = user_id);

-- Admins can manage all favorites
CREATE POLICY "Admins can manage all favorites"
  ON beat_favorites FOR ALL
  USING (
    EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'admin')
  );

-- ============================================================================
-- TRIGGER: Automatically maintain beats.like_count
-- ============================================================================
-- Uses SECURITY DEFINER so normal users can update like_count via the trigger
-- even though they don't have direct UPDATE access on the beats table.
-- This is atomic (no read-then-write race conditions).
-- ============================================================================

CREATE OR REPLACE FUNCTION update_beat_like_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE beats SET like_count = like_count + 1 WHERE id = NEW.beat_id;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE beats SET like_count = GREATEST(like_count - 1, 0) WHERE id = OLD.beat_id;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_beat_favorites_like_count
AFTER INSERT OR DELETE ON beat_favorites
FOR EACH ROW
EXECUTE FUNCTION update_beat_like_count();
