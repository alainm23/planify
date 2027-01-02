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
 * Core Test Runner
 *
 * Main test runner for the core library. Each component has its own test file in the
 * test/core/ directory.
 */

int main (string[] args) {
    Test.init (ref args);

    Planify.Tests.ItemSorting.register_tests ();
    Planify.Tests.AllItemsFilter.register_tests ();
    Planify.Tests.SubitemCache.register_tests ();
    Planify.Tests.ItemReparent.register_tests ();
    Planify.Tests.LabelUnique.register_tests ();
    Planify.Tests.CalDAVSyncFailure.register_tests ();
    Planify.Tests.CalDAVUid.register_tests ();
    Planify.Tests.ItemMemory.register_tests ();
    Planify.Tests.SourceLifecycle.register_tests ();
    Planify.Tests.DeleteCompletedTasks.register_tests ();
    Planify.Tests.DeleteAsync.register_tests ();
    Planify.Tests.SectionCache.register_tests ();
    Planify.Tests.CalDAVCompletion.register_tests ();
    Planify.Tests.CalDAVDuplicate.register_tests ();
    Planify.Tests.CalDAVRoundtrip.register_tests ();
    Planify.Tests.DeckUrl.register_tests ();
    Planify.Tests.RecurringDeadline.register_tests ();
    Planify.Tests.Store.register_tests ();
    Planify.Tests.ClockJump.register_tests ();
    Planify.Tests.TaskList.register_tests ();

    return Test.run ();
}
