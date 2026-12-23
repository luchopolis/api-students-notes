import { BadRequestException } from '@nestjs/common';
import { describe, expect, it } from 'vitest';
import { assertWeightFits } from './weight-limit.util.js';

describe('assertWeightFits', () => {
  it('accepts completing exactly 100, including decimals', () => {
    expect(() => assertWeightFits([50], 50)).not.toThrow();
    expect(() => assertWeightFits([0.1, 64.1], 35.8)).not.toThrow();
  });

  it('rejects exceeding 100', () => {
    expect(() => assertWeightFits([50, 50], 100)).toThrow(BadRequestException);
  });

  it('allows lowering a weight when the sum already exceeds 100', () => {
    expect(() => assertWeightFits([100, 50], 40, 50)).not.toThrow();
    expect(() => assertWeightFits([100, 50], 60, 50)).toThrow(BadRequestException);
  });
});
