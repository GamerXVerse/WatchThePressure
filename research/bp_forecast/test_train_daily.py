"""Check the time alignment and missing-day behavior of the five-day trainer."""
from datetime import date, timedelta
import unittest

import numpy as np

from train_daily import build_examples


class DailyExamplesTests(unittest.TestCase):
    def test_missing_dates_are_not_reinterpreted_as_row_offsets(self):
        start = date(2024, 1, 1)
        daily = {start + timedelta(days=i): np.array([120 + i, 70 + i])
                 for i in (0, 1, 3, 4, 5, 6, 7, 9, 10, 11)}
        days, features, outcomes = build_examples(daily)
        origin = start + timedelta(days=4)
        index = list(days).index(origin.toordinal())
        np.testing.assert_array_equal(outcomes[index], [129, 79])
        self.assertTrue(np.isnan(features[index, 4:6]).all())  # Two days ago was missing.
        self.assertNotIn((start + timedelta(days=7)).toordinal(), days)  # Day +5 was missing.

    def test_future_readings_do_not_change_origin_features(self):
        start = date(2024, 1, 1)
        daily = {start + timedelta(days=i): np.array([120 + i, 70 + i])
                 for i in range(15)}
        origin = start + timedelta(days=7)
        before_days, before, _ = build_examples(daily)
        daily[origin + timedelta(days=1)] = np.array([999, 888])
        after_days, after, _ = build_examples(daily)
        np.testing.assert_array_equal(before[list(before_days).index(origin.toordinal())],
                                      after[list(after_days).index(origin.toordinal())])


if __name__ == "__main__":
    unittest.main()
