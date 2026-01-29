-- =====================================================
-- SUPABASE SQL SETUP SCRIPT
-- =====================================================
-- Kopiraj i zalepi ovaj kod u Supabase SQL Editor
-- https://app.supabase.com/project/_/sql/new
-- =====================================================

-- 1. ENABLE RLS (Row Level Security)
ALTER DATABASE postgres SET "app.jwt_secret" TO 'your-jwt-secret';

-- =====================================================
-- 2. USER PROFILES TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS user_profiles (
  id UUID REFERENCES auth.users(id) PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  full_name TEXT,
  role TEXT DEFAULT 'user' CHECK (role IN ('admin', 'user')),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE user_profiles ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Users can view own profile" 
  ON user_profiles FOR SELECT 
  USING (auth.uid() = id);

CREATE POLICY "Admins can view all profiles" 
  ON user_profiles FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

CREATE POLICY "Admins can update all profiles" 
  ON user_profiles FOR UPDATE 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 3. TRAINING PLANS TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS training_plans (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  html_content TEXT DEFAULT '',
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE training_plans ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Users can view own training plan" 
  ON training_plans FOR SELECT 
  USING (auth.uid() = user_id);

CREATE POLICY "Admins can view all training plans" 
  ON training_plans FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

CREATE POLICY "Admins can update all training plans" 
  ON training_plans FOR ALL 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 4. NUTRITION PLANS TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS nutrition_plans (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  html_content TEXT DEFAULT '',
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE nutrition_plans ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Users can view own nutrition plan" 
  ON nutrition_plans FOR SELECT 
  USING (auth.uid() = user_id);

CREATE POLICY "Admins can view all nutrition plans" 
  ON nutrition_plans FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

CREATE POLICY "Admins can update all nutrition plans" 
  ON nutrition_plans FOR ALL 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 5. SIGNUP SUBMISSIONS TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS signup_submissions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  email TEXT NOT NULL,
  full_name TEXT NOT NULL,
  phone TEXT,
  instagram TEXT,
  package_type TEXT NOT NULL CHECK (package_type IN ('monthly', '3months')),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE signup_submissions ENABLE ROW LEVEL SECURITY;

-- Policies (anyone can submit, admins can view)
CREATE POLICY "Anyone can submit signup" 
  ON signup_submissions FOR INSERT 
  WITH CHECK (true);

CREATE POLICY "Admins can view all signups" 
  ON signup_submissions FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 6. QUESTIONNAIRE SUBMISSIONS TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS questionnaire_submissions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  signup_id UUID REFERENCES signup_submissions(id),
  email TEXT NOT NULL,
  full_name TEXT NOT NULL,
  phone TEXT,
  instagram TEXT,
  package_type TEXT NOT NULL,
  
  -- Questionnaire answers
  gender TEXT,
  age TEXT,
  height TEXT,
  weight TEXT,
  goal_weight TEXT,
  primary_goal TEXT,
  training_experience TEXT,
  gym_access TEXT,
  training_frequency TEXT,
  injuries TEXT,
  health_conditions TEXT,
  medications TEXT,
  diet_type TEXT,
  allergies TEXT,
  meal_preferences TEXT,
  meals_per_day TEXT,
  water_intake TEXT,
  sleep_hours TEXT,
  stress_level TEXT,
  supplements TEXT,
  motivation TEXT,
  additional_notes TEXT,
  
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE questionnaire_submissions ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Anyone can submit questionnaire" 
  ON questionnaire_submissions FOR INSERT 
  WITH CHECK (true);

CREATE POLICY "Admins can view all questionnaires" 
  ON questionnaire_submissions FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 7. CONTACT FORM SUBMISSIONS TABLE
-- =====================================================
CREATE TABLE IF NOT EXISTS contact_submissions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL,
  subject TEXT NOT NULL,
  message TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE contact_submissions ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Anyone can submit contact form" 
  ON contact_submissions FOR INSERT 
  WITH CHECK (true);

CREATE POLICY "Admins can view all contact submissions" 
  ON contact_submissions FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() AND role = 'admin'
    )
  );

-- =====================================================
-- 8. FUNCTIONS & TRIGGERS
-- =====================================================

-- Function: Create user profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.user_profiles (id, email, full_name, role)
  VALUES (
    NEW.id, 
    NEW.email,
    NEW.raw_user_meta_data->>'full_name',
    COALESCE(NEW.raw_user_meta_data->>'role', 'user')
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger: On user signup
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Function: Create default plans for new user
CREATE OR REPLACE FUNCTION public.create_default_plans()
RETURNS TRIGGER AS $$
BEGIN
  -- Create default training plan
  INSERT INTO public.training_plans (user_id, html_content)
  VALUES (
    NEW.id,
    '<!DOCTYPE html>
<html lang="sr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Plan Treninga</title>
    <style>
        body { font-family: Arial, sans-serif; padding: 20px; background: #f5f5f5; }
        .container { max-width: 800px; margin: 0 auto; background: white; padding: 30px; border-radius: 10px; }
        h1 { color: #00D084; text-align: center; }
        p { text-align: center; color: #666; }
    </style>
</head>
<body>
    <div class="container">
        <h1>🏋️ Tvoj Plan Treninga</h1>
        <p>Admin će uskoro kreirati personalizovani plan treninga za tebe!</p>
    </div>
</body>
</html>'
  );

  -- Create default nutrition plan
  INSERT INTO public.nutrition_plans (user_id, html_content)
  VALUES (
    NEW.id,
    '<!DOCTYPE html>
<html lang="sr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Plan Ishrane</title>
    <style>
        body { font-family: Arial, sans-serif; padding: 20px; background: #f5f5f5; }
        .container { max-width: 800px; margin: 0 auto; background: white; padding: 30px; border-radius: 10px; }
        h1 { color: #00D084; text-align: center; }
        p { text-align: center; color: #666; }
    </style>
</head>
<body>
    <div class="container">
        <h1>🥗 Tvoj Plan Ishrane</h1>
        <p>Admin će uskoro kreirati personalizovani plan ishrane za tebe!</p>
    </div>
</body>
</html>'
  );
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger: Create default plans on profile creation
DROP TRIGGER IF EXISTS on_profile_created ON user_profiles;
CREATE TRIGGER on_profile_created
  AFTER INSERT ON user_profiles
  FOR EACH ROW EXECUTE FUNCTION public.create_default_plans();

-- =====================================================
-- 9. CREATE ADMIN USER
-- =====================================================
-- VAŽNO: Prvo napravi admin usera u Supabase Authentication
-- Email: admin@sekulicnenad.com
-- Password: admin123 (ili po želji)
-- Zatim pokreni ovaj update (zameni EMAIL sa pravim admin email-om):

-- UPDATE user_profiles 
-- SET role = 'admin' 
-- WHERE email = 'admin@sekulicnenad.com';

-- =====================================================
-- 10. EMAIL FUNKCIJA (Edge Function)
-- =====================================================
-- Za slanje emailova kreiraj Edge Function u Supabase:
-- https://app.supabase.com/project/_/functions

-- Ime funkcije: send-email
-- Trigger: Database Webhook na questionnaire_submissions INSERT

-- =====================================================
-- GOTOVO! 🎉
-- =====================================================
-- Nakon što pokreniš ovaj SQL:
-- 1. Kreiraj admin usera u Authentication
-- 2. Update-uj role na 'admin' (gore u komentar)
-- 3. Testiraj login sa admin kredencijalima
-- =====================================================
