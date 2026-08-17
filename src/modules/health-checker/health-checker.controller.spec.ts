import type {
  HealthCheckService,
  TypeOrmHealthIndicator,
} from '@nestjs/terminus';

import { HealthCheckerController } from './health-checker.controller';

describe('HealthCheckerController', () => {
  it('pings PostgreSQL through TypeORM', async () => {
    const healthCheckService = {
      check: jest.fn(async (indicators: Array<() => unknown>) => {
        await Promise.all(indicators.map((indicator) => indicator()));

        return { status: 'ok' };
      }),
    };
    const typeOrmHealthIndicator = {
      pingCheck: jest.fn().mockResolvedValue({
        database: { status: 'up' },
      }),
    };

    const controller = new HealthCheckerController(
      healthCheckService as unknown as HealthCheckService,
      typeOrmHealthIndicator as unknown as TypeOrmHealthIndicator,
    );

    await expect(controller.check()).resolves.toEqual({ status: 'ok' });
    expect(typeOrmHealthIndicator.pingCheck).toHaveBeenCalledWith('database');
  });
});
