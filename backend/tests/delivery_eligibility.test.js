const {
  DRIVER_DELIVERY_MIN_FEE_IQD,
  readDeliveryFeeIqd,
  isDriverDeliveryEligible,
} = require('../lib/delivery_eligibility');

describe('store delivery eligibility for taxi drivers', () => {
  test('keeps the threshold at 2000 IQD', () => {
    expect(DRIVER_DELIVERY_MIN_FEE_IQD).toBe(2000);
  });

  test.each([
    [0, false],
    [1999, false],
    [2000, true],
    [3500, true],
  ])('fee %i eligibility is %s', (deliveryFeeIqd, expected) => {
    expect(isDriverDeliveryEligible({ payload: { deliveryFeeIqd } })).toBe(
      expected,
    );
  });

  test('reads legacy Arabic and English delivery fee notes', () => {
    expect(readDeliveryFeeIqd({ noteAr: 'رسوم التوصيل: 2500' })).toBe(2500);
    expect(readDeliveryFeeIqd({ noteEn: 'Delivery fee: 1800' })).toBe(1800);
  });
});
