import { resolveSeedAdminConfig } from './seed-admin.config';

describe('resolveSeedAdminConfig', () => {
  it('uses built-in defaults when env is empty', () => {
    expect(resolveSeedAdminConfig({})).toEqual({
      username: 'admin',
      password: '0123456789',
      fullName: 'Quản trị viên',
      email: 'admin@example.com',
    });
  });

  it('overrides defaults from environment variables', () => {
    expect(
      resolveSeedAdminConfig({
        SEED_ADMIN_USERNAME: 'hospital-admin',
        SEED_ADMIN_PASSWORD: 'ChangeMeNow!',
        SEED_ADMIN_FULL_NAME: 'Hospital Admin',
        SEED_ADMIN_EMAIL: 'admin@hospital.local',
      }),
    ).toEqual({
      username: 'hospital-admin',
      password: 'ChangeMeNow!',
      fullName: 'Hospital Admin',
      email: 'admin@hospital.local',
    });
  });

  it('ignores blank env values', () => {
    expect(
      resolveSeedAdminConfig({
        SEED_ADMIN_USERNAME: '   ',
        SEED_ADMIN_PASSWORD: '',
      }),
    ).toMatchObject({
      username: 'admin',
      password: '0123456789',
    });
  });
});
