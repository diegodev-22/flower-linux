"""GTK interface for the existing FlowerArch wallpaper service."""

from concurrent.futures import ThreadPoolExecutor
import re
import subprocess

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Graphene", "1.0")
gi.require_version("Gsk", "4.0")
from gi.repository import Gdk, Gio, GLib, Graphene, Gsk, Gtk, Pango

import artwork
import workshop as backend


STYLE = b"""
.workshop { background: #17141a; color: #fbf2f8; }
.workshop .card, .workshop .footer { background: #241e28; border: 1px solid #443748; border-radius: 12px; }
.workshop .muted { color: #d4c6d1; }
.workshop .accent { color: #f0bddc; }
.workshop .title { font-size: 25px; font-weight: 700; }
.workshop .project { font-size: 21px; font-weight: 700; }
.workshop .heading { font-weight: 700; }
.workshop .badge { background: #513b4a; color: #ffdeef; border-radius: 7px; padding: 4px 8px; font-weight: 700; }
.workshop list, .workshop notebook, .workshop notebook > header { background: #241e28; }
.workshop notebook > header > tabs > tab { min-height: 34px; padding: 3px 12px; color: #d4c6d1; }
.workshop notebook > header > tabs > tab:checked { color: #ffdeef; box-shadow: inset 0 -3px #efb9da; }
.workshop list > row { padding: 7px; border-radius: 8px; }
.workshop list > row:hover { background: #382e3c; }
.workshop list > row:selected { color: #fff5fa; background: #513c51; }
.workshop .preview { background: #342b39; border-radius: 8px; }
.workshop .setting { border-bottom: 1px solid #443748; padding: 7px 4px; min-height: 42px; }
.workshop entry, .workshop button { min-height: 34px; }
.workshop entry, .workshop button, .workshop switch { background-color: #3c3240; color: #fbf2f8; }
.workshop entry text placeholder { color: #d4c6d1; }
.workshop entry.invalid { box-shadow: inset 0 0 0 2px #ffc0c7; }
.workshop button:hover { background-color: #524255; }
.workshop button:disabled { background-color: #352c39; color: #ad9eac; }
.workshop button.apply { background: #efb9da; color: #2b1d29; font-weight: 700; }
.workshop button.apply:hover { background: #ffd5ed; }
.workshop button.apply:disabled { background: #443644; color: #bfaebc; }
.workshop switch { min-width: 48px; min-height: 26px; }
.workshop switch:checked, .workshop scale highlight { background-color: #efb9da; color: #2b1d29; }
.workshop switch slider, .workshop scale slider { background-color: #fdf2fa; }
.workshop scale trough { min-height: 6px; background-color: #5e5061; }
.workshop .value { color: #fbf2f8; }
.workshop :focus-visible { outline: 2px solid #ffdbef; outline-offset: -2px; }
.workshop .error { color: #ffc0c7; }
"""


def box(vertical=False, gap=0):
    return Gtk.Box(orientation=Gtk.Orientation.VERTICAL if vertical else Gtk.Orientation.HORIZONTAL, spacing=gap)


def label(text="", style=None, lines=0):
    widget = Gtk.Label(label=text, xalign=0, wrap=lines != 1)
    widget.set_wrap_mode(Pango.WrapMode.WORD_CHAR)
    if style:
        widget.add_css_class(style)
    if lines:
        widget.set_lines(lines)
        widget.set_ellipsize(Pango.EllipsizeMode.END)
    return widget


def margins(widget, size):
    widget.set_margin_start(size)
    widget.set_margin_end(size)
    widget.set_margin_top(size)
    widget.set_margin_bottom(size)
    return widget


def scroll(widget):
    area = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER,
                              vscrollbar_policy=Gtk.PolicyType.AUTOMATIC,
                              overlay_scrolling=False, vexpand=True)
    area.set_child(widget)
    return area


class ArtworkImage(Gtk.Widget):
    """Fill library cards; use a separate, uncropped source in the preview."""

    texture = None

    def __init__(self, *, cover):
        super().__init__(overflow=Gtk.Overflow.HIDDEN)
        self.cover = cover

    def do_snapshot(self, snapshot):
        width, height = self.get_width(), self.get_height()
        if self.texture is None or width <= 0 or height <= 0:
            return
        bounds = Graphene.Rect().init(*artwork.image_bounds(
            self.texture.get_width(), self.texture.get_height(), width, height,
            self.get_scale_factor(), cover=self.cover,
        ))
        snapshot.append_scaled_texture(self.texture, Gsk.ScalingFilter.TRILINEAR, bounds)


def art_frame(width, height, *, cover=False):
    frame = Gtk.Overlay(overflow=Gtk.Overflow.HIDDEN)
    frame.set_size_request(width, height)
    frame.add_css_class("preview")
    frame.image = margins(ArtworkImage(cover=cover), 3)
    frame.set_child(frame.image)
    frame.placeholder = Gtk.Image.new_from_icon_name("preferences-desktop-wallpaper-symbolic")
    frame.placeholder.set_pixel_size(min(height, 70) // 2)
    frame.placeholder.set_halign(Gtk.Align.CENTER)
    frame.placeholder.set_valign(Gtk.Align.CENTER)
    frame.placeholder.add_css_class("muted")
    frame.add_overlay(frame.placeholder)
    return frame


def set_art(frame, art):
    frame.image.texture = Gdk.Texture.new_for_pixbuf(art.pixbuf) if art else None
    frame.placeholder.set_visible(art is None)
    frame.image.queue_draw()


def art_description(art):
    source = {"scene": "Scene base layer", "video": "Local video frame",
              "scene-video": "Frame from the scene base layer",
              "image": "Original image", "listing": "Steam Workshop thumbnail"}[art.kind]
    quality = " · Limited resolution" if art.width * art.height < 1280 * 720 else ""
    return f"{source} · {art.width}\N{NO-BREAK SPACE}×\N{NO-BREAK SPACE}{art.height}\N{NO-BREAK SPACE}px{quality}"


def field_row(text, control, error=None):
    row = box(gap=16)
    row.add_css_class("setting")
    words = box(True, 3)
    words.set_hexpand(True)
    words.set_valign(Gtk.Align.CENTER)
    words.append(label(text, "heading"))
    if error is not None:
        words.append(error)
    row.append(words)
    slot = box()
    slot.set_size_request(216, -1)
    slot.set_hexpand(False)
    slot.set_valign(Gtk.Align.CENTER)
    control.update_property([Gtk.AccessibleProperty.LABEL], [text])
    control.set_valign(Gtk.Align.CENTER)
    if isinstance(control, Gtk.Switch):
        control.set_halign(Gtk.Align.START)
    else:
        control.set_hexpand(True)
    slot.append(control)
    row.append(slot)
    return row


def drop_down(names):
    menu = Gtk.DropDown(model=Gtk.StringList.new(names))

    def bind(_factory, item):
        text = item.get_item().get_string()
        item.get_child().set_label(text)
        item.get_child().set_tooltip_text(text)

    for popup in (False, True):
        factory = Gtk.SignalListItemFactory()
        factory.connect("setup", lambda _factory, item, popup=popup:
                        item.set_child(label(lines=0 if popup else 1)))
        factory.connect("bind", bind)
        if popup:
            menu.set_list_factory(factory)
        else:
            menu.set_factory(factory)
    return menu


class Manager(Gtk.ApplicationWindow):
    def __init__(self, application):
        super().__init__(application=application, title="Steam Workshop Wallpapers",
                         default_width=1160, default_height=760)
        self.add_css_class("workshop")
        self.executor = ThreadPoolExecutor(max_workers=2)
        self.thumb_workers = ThreadPoolExecutor(max_workers=2)
        self.cover_worker = ThreadPoolExecutor(max_workers=1)
        self.thumb_pending = 0
        self.thumb_idle = 0
        self.cover_request = None
        self.closed = False
        self.busy = False
        self.preview_process = None
        self.projects = {}
        self.rows = {}
        self.props = {}
        self.drafts = {}
        self.selected = None
        self.has_selection = False
        self.loading = set()
        self.failed = {}
        self.active_title = "Noctalia"
        self.catalog_loading = False
        self.catalog_error = None
        self.compact = False
        self.wide = False
        self.show_library = True
        self.discarding = False
        self.close_dialog = False
        self.filtering = False
        self.saved_error = ""
        self.saved = {}
        self.options = backend.DEFAULTS.copy()
        try:
            self.saved = backend.read_selection()
            if not isinstance(self.saved.get("wallpapers", {}), dict) or any(
                not isinstance(values, dict) for values in self.saved.get("wallpapers", {}).values()
            ):
                raise ValueError("The wallpaper settings have an unexpected format.")
            self.options = backend.renderer_options(self.saved)
        except (OSError, ValueError, TypeError, AttributeError) as error:
            self.saved_error = f"Could not read saved settings: {error}"
            self.saved = {}

        root = box(True, 12)
        self.set_child(margins(root, 14))
        header = box(gap=14)
        heading = box(True, 2)
        heading.set_hexpand(True)
        heading.append(label("STEAM WORKSHOP  /  FLOWERARCH", "accent"))
        heading.append(label("Desktop wallpapers", "title"))
        self.active_status = label("Active: checking…", "muted", 1)
        heading.append(self.active_status)
        header.append(heading)
        self.navigation = Gtk.Button(valign=Gtk.Align.CENTER)
        self.navigation.connect("clicked", self.toggle_library)
        header.append(self.navigation)
        root.append(header)

        self.content = box(gap=12)
        self.content.set_vexpand(True)
        root.append(self.content)
        sidebar = margins(box(True, 8), 12)
        self.sidebar = box(True)
        self.sidebar.add_css_class("card")
        self.sidebar.set_size_request(300, -1)
        self.sidebar.set_hexpand(False)
        self.sidebar.append(sidebar)
        self.content.append(self.sidebar)
        sidebar.append(label("Library", "project"))
        self.search = Gtk.SearchEntry(placeholder_text="Search by title, author, or ID")
        self.search.update_property([Gtk.AccessibleProperty.LABEL], ["Search wallpapers"])
        self.search.connect("search-changed", self.filter_rows)
        sidebar.append(self.search)
        self.filters = ("", "scene", "video", "web", "other")
        self.kind = drop_down(["All types", "Scenes", "Videos", "Web", "Other"])
        self.kind.update_property([Gtk.AccessibleProperty.LABEL], ["Filter by type"])
        self.kind.connect("notify::selected", self.filter_rows)
        sidebar.append(self.kind)
        catalog_status = box(gap=8)
        self.catalog_spinner = Gtk.Spinner(valign=Gtk.Align.CENTER)
        catalog_status.append(self.catalog_spinner)
        self.library_status = label("", "muted", 3)
        self.library_status.set_hexpand(True)
        catalog_status.append(self.library_status)
        sidebar.append(catalog_status)
        self.catalog_retry = Gtk.Button(label="Retry loading", halign=Gtk.Align.START, visible=False)
        self.catalog_retry.connect("clicked", lambda _button: self.reload_catalog())
        sidebar.append(self.catalog_retry)
        self.list = Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE)
        self.list.set_filter_func(self.matches)
        self.no_results = margins(label("", "muted"), 8)
        self.list.set_placeholder(self.no_results)
        self.list.connect("row-selected", self.highlight)
        self.list.connect("row-activated", self.open_details)
        self.library_scroll = scroll(self.list)
        adjustment = self.library_scroll.get_vadjustment()
        adjustment.connect("changed", self.schedule_thumbnails)
        adjustment.connect("value-changed", self.schedule_thumbnails)
        self.library_scroll.connect("map", self.schedule_thumbnails)
        sidebar.append(self.library_scroll)

        self.detail_frame = box(True)
        self.detail_frame.add_css_class("card")
        self.detail_frame.set_hexpand(True)
        self.details = margins(box(True, 7), 12)
        self.detail_frame.append(self.details)
        self.content.append(self.detail_frame)
        self.title = label("Choose a wallpaper", "project", 2)
        self.details.append(self.title)
        self.info = label("Select an item from the library.", "muted", 2)
        self.details.append(self.info)

        self.tabs = Gtk.Notebook(vexpand=True)
        self.details.append(self.tabs)
        self.property_rows = margins(box(True, 4), 10)
        self.properties_scroll = scroll(self.property_rows)
        self.tabs.append_page(self.properties_scroll, Gtk.Label(label="Wallpaper settings"))
        self.global_rows = margins(box(True, 4), 10)
        self.tabs.append_page(scroll(self.global_rows), Gtk.Label(label="Renderer"))
        preview = margins(box(True, 10), 10)
        self.hero = art_frame(-1, 72)
        self.hero.set_vexpand(True)
        preview.append(self.hero)
        preview_actions = box(gap=10)
        self.preview_hint = label("Select a wallpaper to see its image.", "muted")
        self.preview_hint.set_hexpand(True)
        preview_actions.append(self.preview_hint)
        self.preview_button = Gtk.Button(label="Preview in a window", valign=Gtk.Align.CENTER)
        self.preview_button.connect("clicked", self.toggle_preview)
        self.preview_button.set_sensitive(False)
        preview_actions.append(self.preview_button)
        preview.append(preview_actions)
        self.preview_page = preview
        self.tabs.append_page(self.preview_page, Gtk.Label(label="Preview"))
        self.preview_frame = box(True)
        self.preview_frame.add_css_class("card")
        self.preview_frame.set_size_request(400, -1)
        self.preview_frame.set_hexpand(False)
        self.preview_frame.append(margins(label("Preview", "project"), 12))
        self.content.append(self.preview_frame)
        self.build_globals()

        footer = box(True)
        footer.add_css_class("footer")
        actions = margins(box(gap=10), 10)
        self.message = label("", "muted", 2)
        self.message.set_hexpand(True)
        self.message.set_valign(Gtk.Align.CENTER)
        actions.append(self.message)
        self.cancel = Gtk.Button(label="Cancel", valign=Gtk.Align.CENTER)
        self.cancel.connect("clicked", self.cancel_drafts)
        actions.append(self.cancel)
        self.apply_button = Gtk.Button(label="Apply", valign=Gtk.Align.CENTER)
        self.apply_button.add_css_class("apply")
        self.apply_button.connect("clicked", self.apply)
        self.apply_button.set_sensitive(False)
        actions.append(self.apply_button)
        footer.append(actions)
        root.append(footer)

        shortcuts = Gtk.ShortcutController()
        shortcuts.add_shortcut(Gtk.Shortcut.new(Gtk.ShortcutTrigger.parse_string("<Control>f"),
                                               Gtk.CallbackAction.new(self.focus_search)))
        self.add_controller(shortcuts)
        self.connect("realize", self.on_realize)
        self.connect("close-request", self.on_close)
        self.update_layout()
        self.show_properties()
        self.draft_status()
        self.reload_catalog()
        self.thumb_timer = GLib.timeout_add_seconds(30, self.refresh_thumbnails)

    def on_realize(self, _window):
        surface = self.get_surface()
        surface.connect("notify::width", self.on_resize)
        self.on_resize(surface)

    def on_resize(self, surface, *_args):
        width = surface.get_width()
        compact = 0 < width < 810
        if compact != self.compact:
            self.compact = compact
            self.update_layout()
        wide = width >= 1330
        if wide:
            self.preview_frame.set_size_request(max(400, round(width * .38)), -1)
        if wide == self.wide:
            return
        self.wide = wide
        if wide:
            if self.tabs.get_current_page() == 2:
                self.tabs.set_current_page(0)
            self.tabs.remove_page(2)
            self.preview_frame.append(self.preview_page)
        else:
            self.preview_frame.remove(self.preview_page)
            self.tabs.append_page(self.preview_page, Gtk.Label(label="Preview"))
        self.preview_frame.set_visible(wide)

    def update_layout(self):
        show_sidebar = not self.compact or self.show_library
        show_details = not self.compact or not self.show_library
        focus = self.get_focus()
        if focus and (not show_sidebar and focus.is_ancestor(self.sidebar)
                      or not show_details and focus.is_ancestor(self.detail_frame)):
            self.set_focus(None)
        self.sidebar.set_visible(show_sidebar)
        self.detail_frame.set_visible(show_details)
        self.navigation.set_visible(self.compact)
        self.navigation.set_label("View settings" if self.show_library else "Library")
        self.preview_frame.set_visible(self.wide)

    def toggle_library(self, _button):
        self.show_library = not self.show_library
        self.update_layout()
        if self.show_library:
            self.search.grab_focus()
        else:
            self.tabs.grab_focus()

    def focus_search(self, *_args):
        if self.busy:
            return False
        self.show_library = True
        self.update_layout()
        self.search.grab_focus()
        return True

    def open_details(self, _list, _row):
        self.show_library = False
        if self.compact:
            self.update_layout()
            self.tabs.grab_focus()

    def background(self, function, callback, executor=None):
        future = (executor or self.executor).submit(function)

        def deliver():
            if not self.closed and not future.cancelled():
                error = future.exception()
                callback(None if error else future.result(), error)
            return GLib.SOURCE_REMOVE

        future.add_done_callback(lambda _future: GLib.idle_add(deliver))
        return future

    def set_message(self, text, error=False):
        self.message.set_label(text)
        self.message.set_tooltip_text(text)
        self.message.remove_css_class("error" if not error else "muted")
        self.message.add_css_class("error" if error else "muted")

    def reload_catalog(self):
        self.catalog_loading = True
        self.catalog_error = None
        self.filter_rows()
        self.background(backend.catalog, self.load_catalog)

    def load_catalog(self, projects, error):
        self.catalog_loading = False
        self.catalog_error = error
        projects = projects or []
        self.projects = {project.id: project for project in projects}
        if "" not in self.rows:
            self.add_row(None)
        for project in projects:
            self.add_row(project)
        self.refresh_badges()
        if not self.has_selection:
            saved_id = self.saved.get("id") if self.saved.get("enabled") else ""
            row = self.rows.get(saved_id)
            if row and self.matches(row):
                self.list.select_row(row)
        self.filter_rows()

    def add_row(self, project):
        row = Gtk.ListBoxRow()
        row.item_id = project.id if project else ""
        contents = box(gap=9)
        row.thumbnail = art_frame(72, 46, cover=True)
        row.thumbnail_loading = False
        row.thumbnail_checked = None
        contents.append(row.thumbnail)
        words = box(True, 2)
        words.set_hexpand(True)
        words.set_valign(Gtk.Align.CENTER)
        words.append(label(project.title if project else "Noctalia wallpaper", "heading", 2))
        meta = box(gap=6)
        meta.append(label(project.type_label if project else "Static wallpaper", "muted", 1))
        row.badge = label("Active", "badge", 1)
        meta.append(row.badge)
        words.append(meta)
        contents.append(words)
        row.set_tooltip_text(project.title if project else "Noctalia wallpaper")
        row.set_child(contents)
        self.rows[row.item_id] = row
        self.list.append(row)

    def schedule_thumbnails(self, *_args):
        if not self.closed and not self.thumb_idle:
            self.thumb_idle = GLib.idle_add(self.load_visible_thumbnails)

    def refresh_thumbnails(self):
        self.schedule_thumbnails()
        return GLib.SOURCE_CONTINUE

    def load_visible_thumbnails(self):
        self.thumb_idle = 0
        if self.closed or not self.library_scroll.get_mapped():
            return GLib.SOURCE_REMOVE
        adjustment = self.library_scroll.get_vadjustment()
        top, page = adjustment.get_value(), adjustment.get_page_size()
        if not page:
            return GLib.SOURCE_REMOVE
        now = GLib.get_monotonic_time()
        for item_id, row in self.rows.items():
            if self.thumb_pending == 2:
                break
            if not item_id or row.thumbnail_loading or not row.get_mapped():
                continue
            if row.thumbnail_checked is not None and now - row.thumbnail_checked < 30 * GLib.USEC_PER_SEC:
                continue
            success, bounds = row.compute_bounds(self.list)
            if not success or not bounds.get_height():
                continue
            if bounds.get_y() + bounds.get_height() < top or bounds.get_y() >= top + page + 100:
                continue
            row.thumbnail_loading = True
            self.thumb_pending += 1
            project = self.projects[item_id]
            self.background(lambda project=project: artwork.load(project),
                            lambda art, _error, row=row: self.thumbnail_ready(row, art),
                            self.thumb_workers)
        return GLib.SOURCE_REMOVE

    def thumbnail_ready(self, row, art):
        self.thumb_pending -= 1
        row.thumbnail_loading = False
        row.thumbnail_checked = GLib.get_monotonic_time()
        set_art(row.thumbnail, art)
        row.thumbnail.set_tooltip_text(art_description(art) if art else None)
        self.schedule_thumbnails()

    def refresh_badges(self):
        saved = self.saved.get("id") if self.saved.get("enabled") else ""
        active = saved if backend.renderer_running() else ""
        if self.saved_error:
            self.active_status.set_label("Active: could not confirm")
        else:
            active_project = self.projects.get(active)
            self.active_title = active_project.title if active_project else f"Workshop {active}" if active else "Noctalia"
            self.active_status.set_label(f"Active: {self.active_title}")
        self.active_status.set_tooltip_text(self.active_status.get_label())
        for item_id, row in self.rows.items():
            row.badge.set_label("Active" if item_id == active else "Saved")
            row.badge.set_visible(not self.saved_error and item_id in (active, saved))

    def matches(self, row):
        query = self.search.get_text().casefold().split()
        kind = self.filters[self.kind.get_selected()]
        project = self.projects.get(row.item_id)
        if not project:
            return not kind and all(term in "noctalia wallpaper" for term in query)
        bucket = project.kind if project.supported else "other"
        text = " ".join((project.title, project.id, project.publisher)).casefold()
        return (not kind or kind == bucket) and all(term in text for term in query)

    def filter_rows(self, *_args):
        self.filtering = True
        self.list.invalidate_filter()
        if self.has_selection:
            row = self.rows[self.selected.id if self.selected else ""]
            self.list.select_row(row if self.matches(row) else None)
        self.filtering = False
        self.catalog_spinner.set_visible(self.catalog_loading)
        self.catalog_spinner.set_spinning(self.catalog_loading)
        self.catalog_retry.set_visible(self.catalog_error is not None)
        if self.catalog_loading:
            status = "Reading your local collection…"
        elif self.catalog_error:
            status = f"Could not read the Workshop library: {self.catalog_error}"
        elif self.projects:
            count = sum(self.matches(row) for item_id, row in self.rows.items() if item_id)
            status = f"{count} of {len(self.projects)} downloaded wallpapers"
        else:
            status = "No downloaded Workshop wallpapers."
        self.library_status.set_label(status)
        self.library_status.set_tooltip_text(status)
        self.library_status.remove_css_class("muted" if self.catalog_error else "error")
        self.library_status.add_css_class("error" if self.catalog_error else "muted")
        self.no_results.set_label(
            "" if self.catalog_loading or self.catalog_error else
            "No matches. Try another search or change the filter."
        )
        self.schedule_thumbnails()

    def highlight(self, _list, row):
        if row is None or self.filtering:
            return
        project = self.projects.get(row.item_id)
        if self.has_selection and project == self.selected:
            return
        self.stop_preview()
        self.has_selection = True
        self.selected = project
        self.load_cover(project)
        self.title.set_tooltip_text(project.title if project else "Noctalia wallpaper")
        self.title.set_label(project.title if project else "Noctalia wallpaper")
        details = [project.type_label, f"Workshop {project.id}"] if project else ["Select Apply to return to the static wallpaper."]
        if project and project.publisher:
            details.append(project.publisher)
        self.info.set_label("  ·  ".join(details))
        self.info.set_tooltip_text(self.info.get_label())
        if project and project.supported and project.id not in self.props and project.id not in self.failed:
            self.load_properties(project)
        self.show_properties()
        self.properties_scroll.get_vadjustment().set_value(0)
        self.draft_status()

    def load_cover(self, project):
        if self.cover_request is not None:
            self.cover_request.cancel()
            self.cover_request = None
        set_art(self.hero, None)
        self.hero.set_tooltip_text(None)
        if project is None:
            self.preview_hint.set_label("Preview the static wallpaper in Noctalia.")
            return
        self.preview_hint.set_label("Loading local image…")

        def ready(art, error):
            if self.cover_request is not request:
                return
            set_art(self.hero, art)
            source = art_description(art) if art else "No local image is available."
            if error:
                source = f"Could not load the local image: {error}"
            if project.supported:
                hint = "Windowed preview uses the draft without changing the desktop."
            else:
                hint = "This item does not support windowed preview."
            self.preview_hint.set_label(f"{source}\n{hint}")
            self.hero.set_tooltip_text(source)

        request = self.background(lambda: artwork.load(project, preview=True), ready, self.cover_worker)
        self.cover_request = request

    def load_properties(self, project):
        if project.id not in self.loading:
            self.loading.add(project.id)
            self.drafts.setdefault(project.id, self.saved_values(project.id).copy())
            self.background(lambda: backend.discover(project),
                            lambda result, error: self.loaded_properties(project, result, error))

    def loaded_properties(self, project, result, error):
        self.loading.discard(project.id)
        if error:
            self.failed[project.id] = str(error)
        else:
            self.failed.pop(project.id, None)
            self.props[project.id] = result
        if self.selected == project:
            self.show_properties()

    def show_properties(self):
        while child := self.property_rows.get_first_child():
            self.property_rows.remove(child)
        project = self.selected
        ready = self.has_selection and (project is None or project.id in self.props)
        self.apply_button.set_sensitive(ready and not self.saved_error and not self.busy)
        self.preview_button.set_sensitive(ready and project is not None and not self.busy)
        if not self.has_selection:
            self.property_rows.append(label("Select a wallpaper to see its settings.", "muted"))
        elif not project:
            self.property_rows.append(label("Choose the static wallpaper in Noctalia's picker.", "muted"))
        elif not project.supported:
            self.property_rows.append(label("Steam retains this item. The renderer cannot run it as a standalone wallpaper.", "muted"))
        elif project.id in self.loading:
            loading = box(gap=8)
            loading.append(Gtk.Spinner(spinning=True))
            loading.append(label("Reading wallpaper settings…", "muted"))
            self.property_rows.append(loading)
        elif project.id in self.failed:
            self.property_rows.append(label(f"Could not load settings: {self.failed[project.id]}", "error"))
            retry = Gtk.Button(label="Retry", halign=Gtk.Align.START)

            def retry_properties(_button):
                self.load_properties(project)
                self.show_properties()

            retry.connect("clicked", retry_properties)
            self.property_rows.append(retry)
        else:
            properties = self.props[project.id]
            if not properties:
                self.property_rows.append(label("The installed renderer exposes no settings for this wallpaper.", "muted"))
            draft = self.drafts[project.id]
            for prop in properties:
                control, error = self.control(project, prop, draft)
                self.property_rows.append(field_row(prop.label, control, error))
            if properties or self.saved_values(project.id):
                reset = Gtk.Button(label="Reset this draft", halign=Gtk.Align.START)
                reset.connect("clicked", lambda _button: self.reset_draft(project))
                self.property_rows.append(reset)

    def reset_draft(self, project):
        self.drafts[project.id].clear()
        self.show_properties()
        self.draft_status()

    def saved_values(self, item_id):
        return self.saved.get("wallpapers", {}).get(item_id, {})

    def control(self, project, prop, draft):
        if not prop.editable:
            return label("Unavailable on Linux", "muted"), None
        value = draft.get(prop.key, prop.default)
        error = None
        try:
            value = prop.validate(value)
        except ValueError:
            error = label("Invalid saved value. Correct the setting or reset the draft.", "error")
            value = prop.validate(prop.default)

        def changed(new_value):
            if error is not None:
                error.set_visible(False)
            saved = self.saved_values(project.id)
            try:
                unchanged = new_value == prop.validate(saved.get(prop.key, prop.default))
            except ValueError:
                unchanged = False
            if unchanged and prop.key in saved:
                draft[prop.key] = saved[prop.key]
            elif unchanged:
                draft.pop(prop.key, None)
            else:
                draft[prop.key] = new_value
            self.draft_status()

        if prop.kind == "boolean":
            control = Gtk.Switch(active=value == "1")
            control.connect("notify::active", lambda item, _: changed("1" if item.get_active() else "0"))
        elif prop.kind == "slider":
            lo, hi, step = map(float, prop.range())
            if lo == hi:
                return label(value, "muted"), error
            control = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, lo, hi, step or (hi - lo) / 1000)
            digits = min(6, max(0, -prop.range()[2].normalize().as_tuple().exponent)) if step else 3
            control.set_digits(digits)
            control.set_draw_value(False)
            control.set_value(float(value))
            control.set_hexpand(True)
            control.update_property([Gtk.AccessibleProperty.LABEL], [prop.label])

            def display_value(number):
                return number.rstrip("0").rstrip(".") if "." in number else number

            readout = label(display_value(value), "value", 1)
            readout.set_width_chars(6)
            readout.set_xalign(1)
            readout.set_tooltip_text(value)

            def slider_changed(item):
                normalized = prop.validate(f"{item.get_value():.8f}")
                if abs(float(normalized) - item.get_value()) > 0.00000001:
                    item.set_value(float(normalized))
                    return
                readout.set_label(display_value(normalized))
                readout.set_tooltip_text(normalized)
                changed(normalized)

            control.connect("value-changed", slider_changed)
            group = box(gap=8)
            group.append(control)
            group.append(readout)
            control = group
        elif prop.kind == "combo":
            choices = list(prop.choices)
            control = drop_down(list(prop.choices.values()))
            control.set_selected(choices.index(value))
            control.connect("notify::selected", lambda item, _: changed(choices[item.get_selected()]))
        elif prop.kind == "color":
            red, green, blue, alpha = map(float, value.split())
            rgba = Gdk.RGBA()
            rgba.red, rgba.green, rgba.blue, rgba.alpha = red, green, blue, alpha
            dialog = Gtk.ColorDialog(title=prop.label, with_alpha=True)
            control = Gtk.ColorDialogButton(dialog=dialog)
            control.set_rgba(rgba)
            control.set_hexpand(True)
            control.update_property([Gtk.AccessibleProperty.LABEL], [prop.label])
            readout = label("", "value", 1)

            def show_color(color):
                channels = [round(channel * 255) for channel in (color.red, color.green, color.blue, color.alpha)]
                readout.set_label("#" + "".join(f"{channel:02X}" for channel in channels[:3]))
                readout.set_tooltip_text(color.to_string())

            show_color(rgba)

            def color_changed(item, _prop):
                color = item.get_rgba()
                show_color(color)
                changed(f"{color.red:.6f} {color.green:.6f} {color.blue:.6f} {color.alpha:.6f}")

            control.connect("notify::rgba", color_changed)
            group = box(gap=8)
            group.append(control)
            group.append(readout)
            control = group
        else:
            control = Gtk.Entry(text=value, width_chars=12)
            control.connect("changed", lambda item: changed(item.get_text()))
        return control, error

    def build_globals(self):
        self.global_rows.append(label("Renderer settings are saved when you apply a Workshop wallpaper.", "muted"))
        self.fps = Gtk.Entry(text=str(self.options["fps"]), input_purpose=Gtk.InputPurpose.DIGITS,
                             width_chars=8)
        self.global_rows.append(field_row("Frame rate limit (1–120 FPS)", self.fps))
        self.scalings = list(backend.SCALING)
        self.scale = drop_down(list(backend.SCALING.values()))
        self.scale.set_selected(self.scalings.index(self.options["scaling"]))
        self.global_rows.append(field_row("Scaling", self.scale))
        try:
            names = [monitor["name"] for monitor in backend.hypr_json("monitors")]
        except (OSError, ValueError, subprocess.SubprocessError):
            names = []
        saved = self.options["monitor"]
        available = ["All outputs", *names]
        if saved and saved not in names:
            names.append(saved)
            available.append(f"{saved} · disconnected")
        self.monitors = ["", *names]
        self.monitor = drop_down(available)
        self.monitor.set_selected(self.monitors.index(saved))
        self.global_rows.append(field_row("Monitor", self.monitor))
        self.fullscreen = Gtk.Switch(active=self.options["pause_fullscreen"])
        self.gaming = Gtk.Switch(active=self.options["pause_gaming"])
        self.global_rows.append(field_row("Pause in fullscreen", self.fullscreen))
        self.global_rows.append(field_row("Pause on game workspaces", self.gaming))
        self.global_rows.append(label("File, texture, and Windows shortcut settings cannot be edited here. "
                                      "Effects and preset support depend on the renderer.", "muted"))
        self.fps.connect("changed", self.fps_changed)
        for control in (self.scale, self.monitor):
            control.connect("notify::selected", lambda _control, _param: self.draft_status())
        for control in (self.fullscreen, self.gaming):
            control.connect("notify::active", lambda _control, _param: self.draft_status())

    def fps_changed(self, entry):
        entry.remove_css_class("invalid")
        self.draft_status()

    def renderer_draft(self):
        fps = self.fps.get_text().strip()
        digits = fps.lstrip("0") or "0"
        return {"fps": int(digits) if fps and re.fullmatch(r"[0-9]{1,3}", digits) else fps,
                "scaling": self.scalings[self.scale.get_selected()],
                "monitor": self.monitors[self.monitor.get_selected()], "pause_fullscreen": self.fullscreen.get_active(),
                "pause_gaming": self.gaming.get_active()}

    def dirty_wallpapers(self):
        return {item_id for item_id, draft in self.drafts.items() if draft != self.saved_values(item_id)}

    def draft_status(self):
        if self.saved_error:
            self.set_message(self.saved_error, error=True)
            return
        dirty = self.dirty_wallpapers()
        current_dirty = self.selected is not None and self.selected.id in dirty
        other = len(dirty) - current_dirty
        status = []
        if current_dirty:
            status.append("Unsaved wallpaper settings")
        if self.renderer_draft() != self.options:
            status.append("Unsaved renderer settings")
        if other:
            status.append("1 other wallpaper draft" if other == 1 else f"{other} other wallpaper drafts")
        if status:
            self.set_message(" · ".join(status) + ".")
        else:
            self.set_message("Changes remain a draft until you select Apply.")

    def validate_draft(self, project):
        if project is None:
            return {}, {}
        options = self.renderer_draft()
        if type(options["fps"]) is not int or not 1 <= options["fps"] <= 120:
            self.tabs.set_current_page(1)
            self.fps.add_css_class("invalid")
            self.fps.grab_focus()
            raise ValueError("Enter a whole number from 1 to 120 for the frame rate limit.")
        options = backend.renderer_options({"renderer": options})
        try:
            values = backend.validate_properties(project, self.drafts[project.id], self.props[project.id])
        except ValueError as error:
            self.tabs.set_current_page(0)
            raise ValueError(f"Check wallpaper settings: {error}") from error
        return options, values

    def toggle_preview(self, _button):
        if self.preview_process is not None:
            self.stop_preview()
            return
        project = self.selected
        if project is None:
            return
        try:
            options, values = self.validate_draft(project)
            self.preview_process = backend.start_preview(project, options, values, self.props[project.id])
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            self.set_message(str(error), error=True)
            return
        self.preview_button.set_label("Close windowed preview")
        proc = self.preview_process

        def watch():
            if self.preview_process is not proc:
                return GLib.SOURCE_REMOVE
            if proc.poll() is None:
                return GLib.SOURCE_CONTINUE
            if proc.returncode:
                self.set_message("The renderer could not open a windowed preview. The thumbnail is still available.", True)
            self.stop_preview()
            return GLib.SOURCE_REMOVE

        GLib.timeout_add(250, watch)

    def stop_preview(self):
        if self.preview_process is not None:
            backend.terminate(self.preview_process)
            self.preview_process = None
            self.preview_button.set_label("Preview in a window")

    def apply(self, _button):
        if not self.apply_button.get_sensitive():
            return
        project = self.selected
        if self.compact and self.show_library:
            self.show_library = False
            self.update_layout()
        try:
            options, values = self.validate_draft(project)
        except ValueError as error:
            self.set_message(str(error), error=True)
            return
        self.stop_preview()
        self.busy = True
        focus = self.get_focus()
        if focus and focus.is_ancestor(self.content):
            self.set_focus(None)
        self.content.set_sensitive(False)
        self.navigation.set_sensitive(False)
        self.apply_button.set_sensitive(False)
        self.cancel.set_sensitive(False)
        self.set_message("Checking the wallpaper before saving…")
        self.background(lambda: backend.apply(project, options, values), self.applied)

    def applied(self, saved, error):
        self.busy = False
        self.content.set_sensitive(True)
        self.navigation.set_sensitive(True)
        self.cancel.set_sensitive(True)
        self.apply_button.set_sensitive(True)
        if error:
            self.set_message(str(error), error=True)
        else:
            self.saved = saved
            self.options = backend.renderer_options(saved)
            if self.selected:
                draft = self.drafts[self.selected.id]
                draft.clear()
                draft.update(self.saved_values(self.selected.id))
                self.fps.set_text(str(self.options["fps"]))
            self.refresh_badges()
            self.filter_rows()
            if self.dirty_wallpapers() or self.renderer_draft() != self.options:
                self.set_message("Wallpaper applied. Other drafts remain unsaved.")
            else:
                self.set_message("Wallpaper applied. It will be restored at login.")

    def cancel_drafts(self, _button):
        self.discarding = True
        self.close()

    def confirm_close(self, dialog, result):
        self.close_dialog = False
        try:
            if dialog.choose_finish(result) == 1:
                self.cancel_drafts(None)
        except GLib.Error:
            pass

    def on_close(self, _window):
        if self.busy or self.close_dialog:
            return True
        if not self.discarding and (self.dirty_wallpapers() or self.renderer_draft() != self.options):
            dialog = Gtk.AlertDialog(message="There are unsaved changes",
                                     detail="Closing the window discards the drafts.",
                                     buttons=["Continue editing", "Discard and close"],
                                     default_button=0, cancel_button=0)
            self.close_dialog = True
            dialog.choose(self, None, self.confirm_close)
            return True
        self.closed = True
        self.stop_preview()
        GLib.source_remove(self.thumb_timer)
        if self.thumb_idle:
            GLib.source_remove(self.thumb_idle)
        self.executor.shutdown(wait=False, cancel_futures=True)
        self.thumb_workers.shutdown(wait=False, cancel_futures=True)
        self.cover_worker.shutdown(wait=False, cancel_futures=True)
        return False


def launch():
    app = Gtk.Application(application_id="local.flowerarch.WorkshopWallpapers",
                          flags=Gio.ApplicationFlags.DEFAULT_FLAGS)

    def activate(application):
        if window := application.get_active_window():
            window.present()
            return
        Gtk.Settings.get_default().set_property("gtk-interface-color-scheme", Gtk.InterfaceColorScheme.DARK)
        css = Gtk.CssProvider()
        css.load_from_data(STYLE)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                                 Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        Manager(application).present()

    app.connect("activate", activate)
    app.run([])
