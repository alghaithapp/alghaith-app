const {
  calculateFare,
  fareForType,
  isEconomicOnlyDistance,
} = require('../services/taxi_pricing_service');

describe('Taxi Pricing Service', () => {
  describe('fareForType', () => {
    it('tuktuk up to 2km is 1000', async () => {
      await expect(fareForType(1.0, 'tuktuk')).resolves.toBe(1000);
      await expect(fareForType(2.0, 'tuktuk')).resolves.toBe(1000);
    });

    it('tuktuk 3km is 1250', async () => {
      await expect(fareForType(3.0, 'tuktuk')).resolves.toBe(1250);
    });

    it('wazz up to 2km is 1500', async () => {
      await expect(fareForType(1.5, 'wazz')).resolves.toBe(1500);
      await expect(fareForType(2.0, 'wazz')).resolves.toBe(1500);
    });

    it('wazz 3km rounds to nearest 250', async () => {
      // 1500 + 300 = 1800 → أقرب فئة 250 هي 1750
      await expect(fareForType(3.0, 'wazz')).resolves.toBe(1750);
    });

    it('economic minimum 2000 through 1.5km', async () => {
      await expect(fareForType(1.0, 'economic')).resolves.toBe(2000);
      await expect(fareForType(1.5, 'economic')).resolves.toBe(2000);
      await expect(fareForType(2.0, 'economic')).resolves.toBe(2250);
    });

    it('economic 3km is 2750', async () => {
      await expect(fareForType(3.0, 'economic')).resolves.toBe(2750);
    });

    it('economic 5km is 3750', async () => {
      await expect(fareForType(5.0, 'economic')).resolves.toBe(3750);
    });

    it('rounds to nearest 250 IQD', () => {
      const { roundFareToNearestStep } = require('../services/taxi_pricing_service');
      expect(roundFareToNearestStep(1430)).toBe(1500);
      expect(roundFareToNearestStep(1700)).toBe(1750);
      expect(roundFareToNearestStep(1370)).toBe(1250);
    });

    it('maps super to economic', async () => {
      await expect(fareForType(1.0, 'super')).resolves.toBe(2000);
    });

    it('charges 400 IQD per km after 15km', async () => {
      await expect(fareForType(15, 'economic')).resolves.toBe(8750);
      await expect(fareForType(20, 'economic')).resolves.toBe(10750);
    });

    it('does not cap long-distance fares', async () => {
      await expect(fareForType(200, 'economic')).resolves.toBe(82750);
    });

    it('allows only economic above 10km', () => {
      expect(isEconomicOnlyDistance(10)).toBe(false);
      expect(isEconomicOnlyDistance(10.01)).toBe(true);
    });
  });

  describe('calculateFare', () => {
    it('returns fare for selected type', async () => {
      const result = await calculateFare(3.0, 'tuktuk');
      expect(result.fare).toBe(1250);
      expect(result.fareEconomic).toBe(2750);
    });
  });
});
