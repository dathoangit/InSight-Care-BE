import { join } from 'node:path';

import { getTypeOrmMigrationsGlob } from './typeorm-migrations.path';

describe('getTypeOrmMigrationsGlob', () => {
  it('resolves migrations relative to the compiled database directory', () => {
    const compiledRootDir = join('C:', 'app', 'dist', 'database');

    expect(getTypeOrmMigrationsGlob(compiledRootDir)).toBe(
      join(compiledRootDir, 'migrations', '*.js'),
    );
  });
});
