/*
 * Copyright © 2026 Alain M. (https://github.com/alainm23/planify)
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 3 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, write to the
 * Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
 * Boston, MA 02110-1301 USA
 */

/**
 * Clock Jump Tests: suspend and clock changes are detected so reminders are rescheduled.
 */

namespace Planify.Tests.ClockJump {
    private const int64 MINUTE = 60 * TimeSpan.SECOND;
    private const int64 START_REAL = 1000000 * TimeSpan.SECOND;
    private const int64 START_MONOTONIC = 500 * TimeSpan.SECOND;

    private void test_normal_tick_is_not_a_jump () {
        var detector = new Utils.ClockJumpDetector (START_REAL, START_MONOTONIC);

        assert_false (detector.check (START_REAL + MINUTE, START_MONOTONIC + MINUTE));
        // A late timeout is still not a jump: both clocks advanced the same.
        assert_false (detector.check (START_REAL + 5 * MINUTE, START_MONOTONIC + 5 * MINUTE));
    }

    // Suspended for 3 hours: the monotonic clock only saw the minute before sleeping.
    private void test_suspend_is_a_jump () {
        var detector = new Utils.ClockJumpDetector (START_REAL, START_MONOTONIC);

        assert_true (detector.check (START_REAL + 180 * MINUTE, START_MONOTONIC + MINUTE));
        assert_cmpint ((int) (detector.last_jump / MINUTE), CompareOperator.EQ, 179);
    }

    private void test_clock_set_back_is_a_jump () {
        var detector = new Utils.ClockJumpDetector (START_REAL, START_MONOTONIC);

        assert_true (detector.check (START_REAL - 60 * MINUTE, START_MONOTONIC + MINUTE));
    }

    // Small NTP corrections must not reschedule every reminder.
    private void test_small_drift_is_ignored () {
        var detector = new Utils.ClockJumpDetector (START_REAL, START_MONOTONIC);

        assert_false (detector.check (START_REAL + MINUTE + 5 * TimeSpan.SECOND, START_MONOTONIC + MINUTE));
    }

    // After a jump, the next normal tick is measured from the new times.
    private void test_jump_is_reported_once () {
        var detector = new Utils.ClockJumpDetector (START_REAL, START_MONOTONIC);

        assert_true (detector.check (START_REAL + 180 * MINUTE, START_MONOTONIC + MINUTE));
        assert_false (detector.check (START_REAL + 181 * MINUTE, START_MONOTONIC + 2 * MINUTE));
    }

    public void register_tests () {
        Test.add_func ("/core/clock_jump/normal_tick_is_not_a_jump", test_normal_tick_is_not_a_jump);
        Test.add_func ("/core/clock_jump/suspend_is_a_jump", test_suspend_is_a_jump);
        Test.add_func ("/core/clock_jump/clock_set_back_is_a_jump", test_clock_set_back_is_a_jump);
        Test.add_func ("/core/clock_jump/small_drift_is_ignored", test_small_drift_is_ignored);
        Test.add_func ("/core/clock_jump/jump_is_reported_once", test_jump_is_reported_once);
    }
}
