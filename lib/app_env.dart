/// 앱이 붙을 Supabase 환경. 빌드할 때 `--dart-define=APP_ENV=prod`로 고른다.
/// 지정하지 않으면 dev다. 스토어에 올리는 빌드는 반드시 prod로 빌드한다.
///
/// publishable key는 앱에 포함되는 공개 키다. 권한은 RLS로 검사한다.
library;

const appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
const isProd = appEnv == 'prod';

const supabaseUrl = isProd
    ? 'https://zykviymtkudfsxogtfez.supabase.co'
    : 'https://hlygonavhxobsprxridh.supabase.co';
const supabasePublishableKey = isProd
    ? 'sb_publishable_XIkp1u6xjNDHYSjYPHU3jQ_6ByxmbD4'
    : 'sb_publishable_KzqiGUhVZaNRrkaKjQKArQ_ZD_6qAMz';

/// 오타(`APP_ENV=production` 등)로 조용히 dev에 붙지 않게 막는다.
void checkAppEnv() {
  if (appEnv != 'dev' && appEnv != 'prod') {
    throw StateError('APP_ENV는 dev 또는 prod여야 한다: $appEnv');
  }
}
