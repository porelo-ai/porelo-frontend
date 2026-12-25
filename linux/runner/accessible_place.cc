#include "accessible_place.h"

#include <atk/atk.h>

// Flutter's controls add their place to that of the tree's top, an AtkPlug embedded in an AtkSocket of this same
// process. Once embedded, the accessibility bridge (libatk-bridge) has the plug ask its socket over D-Bus and
// block until the answer comes, which only the blocked thread could give.

static GtkWidget* flutter_view = nullptr;
static gint (*flutter_get_n_children)(AtkObject*) = nullptr;

static void get_extents(AtkComponent* plug, gint* x, gint* y, gint* width,
                        gint* height, AtkCoordType coord_type) {
  *x = *y = *width = *height = -1;
  if (flutter_view == nullptr) {
    return;
  }
  // GTK's own answer for the view, in the logical pixels Flutter's controls are in too.
  atk_component_get_extents(
      ATK_COMPONENT(gtk_widget_get_accessible(flutter_view)), x, y, width,
      height, coord_type);
  if (coord_type == ATK_XY_PARENT) {
    // The plug fills its socket; GTK would answer with the place on the screen.
    *x = *y = 0;
  }
}

static void get_position(AtkComponent* plug, gint* x, gint* y,
                         AtkCoordType coord_type) {
  gint width, height;
  get_extents(plug, x, y, &width, &height, coord_type);
}

static void get_size(AtkComponent* plug, gint* width, gint* height) {
  gint x, y;
  get_extents(plug, &x, &y, width, height, ATK_XY_WINDOW);
}

// The bridge puts its functions into the plug's table when the message that it is embedded arrives, and in the
// same call then counts the plug's children: so this always runs right after them, and before any question.
static gint get_n_children(AtkObject* plug) {
  AtkComponentIface* component = ATK_COMPONENT_GET_IFACE(plug);
  component->get_extents = get_extents;
  component->get_position = get_position;
  component->get_size = get_size;
  return flutter_get_n_children(plug);
}

void accessible_place_answer_from(GtkWidget* view) {
  // The type is private to Flutter: one that is gone, or no plug any more, is left alone.
  GType type = g_type_from_name("FlViewAccessible");
  if (flutter_get_n_children != nullptr || !g_type_is_a(type, ATK_TYPE_PLUG)) {
    return;
  }
  auto* plug_class = static_cast<AtkObjectClass*>(g_type_class_peek(type));
  if (plug_class == nullptr || plug_class->get_n_children == nullptr) {
    return;
  }
  flutter_view = view;
  g_object_add_weak_pointer(G_OBJECT(view),
                            reinterpret_cast<gpointer*>(&flutter_view));
  flutter_get_n_children = plug_class->get_n_children;
  plug_class->get_n_children = get_n_children;
}
