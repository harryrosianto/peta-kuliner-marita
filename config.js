// Sambungan ke Supabase. Ambil dua nilai ini dari Supabase: Project Settings → API (atau "API Keys").
// supabaseKey = "publishable key" (sb_publishable_…) atau "anon public key". Kunci ini memang boleh publik;
// keamanannya dijaga oleh aturan Row Level Security di supabase/schema.sql.
// JANGAN PERNAH menaruh "service_role" / "secret key" di sini — kunci itu membuka seluruh database.
window.PETA_CONFIG = {
  supabaseUrl: 'https://rmhxibbcxvmdnmotcrky.supabase.co',
  supabaseKey: 'sb_publishable_UTUPGchsHlZ_J92R1UoMvg_dIjrV4FP'
};
