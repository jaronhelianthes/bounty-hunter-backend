-- Enable Row Level Security by default
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO postgres, anon, authenticated, service_role;

-- Create users profile table (extends Supabase auth.users)
CREATE TABLE profiles (
  id UUID REFERENCES auth.users(id) PRIMARY KEY,
  email TEXT,
  full_name TEXT,
  avatar_url TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS on profiles
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Users can only see and update their own profile
CREATE POLICY "Users can view own profile" ON profiles
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can update own profile" ON profiles
  FOR UPDATE USING (auth.uid() = id);

-- Auto-create profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, avatar_url)
  VALUES (
    NEW.id,
    NEW.email,
    NEW.raw_user_meta_data->>'full_name',
    NEW.raw_user_meta_data->>'avatar_url'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Bounties table
CREATE TABLE bounties (
  id TEXT PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  title TEXT NOT NULL,
  repo_owner TEXT NOT NULL,
  repo_name TEXT NOT NULL,
  issue_number INTEGER NOT NULL,
  url TEXT NOT NULL,
  price INTEGER,
  description TEXT,
  tech_stack JSONB DEFAULT '[]'::jsonb,
  
  -- Untouched detection metrics
  attempts_count INTEGER DEFAULT 0,
  assigned_count INTEGER DEFAULT 0,
  pr_count INTEGER DEFAULT 0,
  posted_at TIMESTAMP WITH TIME ZONE NOT NULL,
  age_hours REAL,
  
  -- Quality metrics
  score INTEGER,
  has_acceptance_criteria BOOLEAN DEFAULT FALSE,
  maintainer_active BOOLEAN DEFAULT FALSE,
  is_validated BOOLEAN DEFAULT FALSE,
  
  -- System metadata
  last_checked TIMESTAMP WITH TIME ZONE,
  status TEXT DEFAULT 'untouched',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  
  UNIQUE(user_id, repo_owner, repo_name, issue_number)
);

-- Enable RLS on bounties
ALTER TABLE bounties ENABLE ROW LEVEL SECURITY;

-- Users can only see their own bounties
CREATE POLICY "Users can view own bounties" ON bounties
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own bounties" ON bounties
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own bounties" ON bounties
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own bounties" ON bounties
  FOR DELETE USING (auth.uid() = user_id);

-- Create indexes for performance
CREATE INDEX idx_bounties_user_id ON bounties(user_id);
CREATE INDEX idx_bounties_status ON bounties(status);
CREATE INDEX idx_bounties_score ON bounties(score);
CREATE INDEX idx_bounties_posted_at ON bounties(posted_at);

-- User filter preferences
CREATE TABLE user_filters (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL UNIQUE,
  max_age_hours REAL DEFAULT 24,
  max_attempts INTEGER DEFAULT 0,
  max_assigned INTEGER DEFAULT 0,
  min_price INTEGER DEFAULT 100,
  max_price INTEGER,
  min_score INTEGER DEFAULT 70,
  tech_stack_include JSONB DEFAULT '[]'::jsonb,
  tech_stack_exclude JSONB DEFAULT '[]'::jsonb,
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS on user_filters
ALTER TABLE user_filters ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own filters" ON user_filters
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own filters" ON user_filters
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own filters" ON user_filters
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own filters" ON user_filters
  FOR DELETE USING (auth.uid() = user_id);

-- Repository watch list
CREATE TABLE watched_repos (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  owner TEXT NOT NULL,
  name TEXT NOT NULL,
  labels JSONB DEFAULT '["bounty"]'::jsonb,
  active BOOLEAN DEFAULT TRUE,
  verified BOOLEAN DEFAULT FALSE,
  last_poll TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  
  UNIQUE(user_id, owner, name)
);

-- Enable RLS on watched_repos
ALTER TABLE watched_repos ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own watched repos" ON watched_repos
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own watched repos" ON watched_repos
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own watched repos" ON watched_repos
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own watched repos" ON watched_repos
  FOR DELETE USING (auth.uid() = user_id);

-- Create index
CREATE INDEX idx_watched_repos_user_id ON watched_repos(user_id);
CREATE INDEX idx_watched_repos_active ON watched_repos(active);

-- User claims tracking
CREATE TABLE user_claims (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
  bounty_id TEXT REFERENCES bounties(id) ON DELETE CASCADE NOT NULL,
  claimed_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  notes TEXT,
  
  UNIQUE(user_id, bounty_id)
);

-- Enable RLS on user_claims
ALTER TABLE user_claims ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own claims" ON user_claims
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own claims" ON user_claims
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own claims" ON user_claims
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own claims" ON user_claims
  FOR DELETE USING (auth.uid() = user_id);

-- Create index
CREATE INDEX idx_user_claims_user_id ON user_claims(user_id);
CREATE INDEX idx_user_claims_bounty_id ON user_claims(bounty_id);
