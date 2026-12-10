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
 *
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

// The monotonic clock stops during suspend and ignores clock changes, so the wall
// clock pulling ahead of it (or behind) means timers based on it are now off.
public class Utils.ClockJumpDetector : GLib.Object {
    public const int64 DEFAULT_THRESHOLD = 90 * TimeSpan.SECOND;

    public int64 threshold { get; construct; }
    public int64 last_jump { get; private set; default = 0; }

    private int64 last_real_time;
    private int64 last_monotonic_time;

    public ClockJumpDetector (int64 real_time, int64 monotonic_time, int64 threshold = DEFAULT_THRESHOLD) {
        Object (threshold: threshold);
        last_real_time = real_time;
        last_monotonic_time = monotonic_time;
    }

    public bool check (int64 real_time, int64 monotonic_time) {
        last_jump = (real_time - last_real_time) - (monotonic_time - last_monotonic_time);
        last_real_time = real_time;
        last_monotonic_time = monotonic_time;

        return last_jump > threshold || last_jump < -threshold;
    }
}
