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
 * Deck URL Tests: the Deck API address is derived from the CalDAV endpoint saved with the account.
 */

namespace Planify.Tests.DeckUrl {
    private void assert_deck_base_url (string server_url, string expected) {
        var data = new Objects.SourceCalDAVData.from_json ("{\"server_url\":\"%s\"}".printf (server_url));

        assert_cmpstr (data.deck_base_url, CompareOperator.EQ, expected);
    }

    private void test_nextcloud_at_root () {
        assert_deck_base_url ("https://example.com/remote.php/dav/", "https://example.com/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com/remote.php/webdav", "https://example.com/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com:8443/remote.php/dav", "https://example.com:8443/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com//remote.php/dav", "https://example.com/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com", "https://example.com/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com/dav/", "https://example.com/index.php/apps/deck/api/v1.0");
    }

    private void test_nextcloud_in_folder () {
        assert_deck_base_url ("https://example.com/nextcloud/remote.php/dav/", "https://example.com/nextcloud/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com/nextcloud/remote.php/webdav", "https://example.com/nextcloud/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com:8443/apps/my%20cloud/remote.php/dav", "https://example.com:8443/apps/my%20cloud/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("http://[::1]:8080/nextcloud/remote.php/dav", "http://[::1]:8080/nextcloud/index.php/apps/deck/api/v1.0");
        assert_deck_base_url ("https://example.com/remote.php/cloud/remote.php/dav", "https://example.com/remote.php/cloud/index.php/apps/deck/api/v1.0");
    }

    public void register_tests () {
        Test.add_func ("/core/deck_url/nextcloud_at_root", test_nextcloud_at_root);
        Test.add_func ("/core/deck_url/nextcloud_in_folder", test_nextcloud_in_folder);
    }
}
