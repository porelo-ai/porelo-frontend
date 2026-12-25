#ifndef FLUTTER_ACCESSIBLE_PLACE_H_
#define FLUTTER_ACCESSIBLE_PLACE_H_

#include <gtk/gtk.h>

// Has the place of Flutter's accessible tree answered from |view|, the window's one Flutter view, in this
// process. Without it each question for a control's place holds the window for 25 seconds.
void accessible_place_answer_from(GtkWidget* view);

#endif  // FLUTTER_ACCESSIBLE_PLACE_H_
