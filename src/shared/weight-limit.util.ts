import { BadRequestException } from '@nestjs/common';

const TOLERANCE = 0.01;

/**
 * Rechaza un peso que haga pasar de 100 la suma de sus hermanas. Al editar (`previous`),
 * bajar un peso siempre se permite para poder corregir datos que ya excedían el 100.
 */
export function assertWeightFits(siblingWeights: number[], weight: number, previous = 0): void {
  const others = siblingWeights.reduce((total, value) => total + value, 0);
  if (weight > previous && others + weight > 100 + TOLERANCE) {
    const available = Math.max(0, Math.round((100 - others) * 100) / 100);
    throw new BadRequestException(`Weights cannot add up to more than 100 (available: ${available}).`);
  }
}
