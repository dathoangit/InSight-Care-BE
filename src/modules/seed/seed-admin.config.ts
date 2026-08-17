export interface ISeedAdminConfig {
  username: string;
  password: string;
  fullName: string;
  email: string;
}

const DEFAULT_SEED_ADMIN: ISeedAdminConfig = {
  username: 'admin',
  password: '0123456789',
  fullName: 'Quản trị viên',
  email: 'admin@example.com',
};

function readEnvValue(
  env: NodeJS.Dict<string>,
  key: string,
): string | undefined {
  const value = env[key]?.trim();

  return value || undefined;
}

export function resolveSeedAdminConfig(
  env: NodeJS.Dict<string> = process.env,
): ISeedAdminConfig {
  return {
    username:
      readEnvValue(env, 'SEED_ADMIN_USERNAME') ?? DEFAULT_SEED_ADMIN.username,
    password:
      readEnvValue(env, 'SEED_ADMIN_PASSWORD') ?? DEFAULT_SEED_ADMIN.password,
    fullName:
      readEnvValue(env, 'SEED_ADMIN_FULL_NAME') ?? DEFAULT_SEED_ADMIN.fullName,
    email: readEnvValue(env, 'SEED_ADMIN_EMAIL') ?? DEFAULT_SEED_ADMIN.email,
  };
}
