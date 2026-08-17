import { join } from 'node:path';

export function getTypeOrmMigrationsGlob(
  compiledRootDir: string = __dirname,
): string {
  return join(compiledRootDir, 'migrations', '*.js');
}
