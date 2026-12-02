#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"
#include "scale_watch.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* primary_selection;
  FlMethodChannel* clipboard;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Answers a pending "get"; text is null when the selection holds no text.
static void primary_text_cb(GtkClipboard* clipboard, const gchar* text,
                            gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(FlValue) value =
      text != nullptr ? fl_value_new_string(text) : fl_value_new_null();
  fl_method_call_respond_success(call, value, nullptr);
}

// The PRIMARY selection, which Flutter's Clipboard does not cover (see
// lib/core/desktop/primary_selection.dart).
static void primary_selection_cb(FlMethodChannel* channel, FlMethodCall* call,
                                 gpointer user_data) {
  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_PRIMARY);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (g_strcmp0(method, "get") == 0) {
    gtk_clipboard_request_text(clipboard, primary_text_cb, g_object_ref(call));
  } else if (g_strcmp0(method, "set") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    gtk_clipboard_set_text(clipboard, fl_value_get_string(args), -1);
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// --- the CLIPBOARD selection beyond text (lib/core/desktop/clipboard_image.dart)

// Bumped whenever another program (or this one) takes the clipboard, so
// the app reads it only when it changed.
static gint64 clipboard_serial = 0;

static void clipboard_owner_change_cb(GtkClipboard* clipboard, GdkEvent* event,
                                      gpointer user_data) {
  clipboard_serial++;
}

static void clipboard_targets_cb(GtkClipboard* clipboard, GdkAtom* atoms,
                                 gint n, gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(FlValue) value = fl_value_new_map();
  fl_value_set_string_take(
      value, "text",
      fl_value_new_bool(atoms != nullptr && gtk_targets_include_text(atoms, n)));
  fl_value_set_string_take(
      value, "image",
      fl_value_new_bool(atoms != nullptr &&
                        gtk_targets_include_image(atoms, n, FALSE)));
  fl_method_call_respond_success(call, value, nullptr);
}

static void clipboard_image_cb(GtkClipboard* clipboard, GdkPixbuf* pixbuf,
                               gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  gchar* buf = nullptr;
  gsize len = 0;
  if (pixbuf == nullptr ||
      !gdk_pixbuf_save_to_buffer(pixbuf, &buf, &len, "png", nullptr, nullptr)) {
    g_autoptr(FlValue) none = fl_value_new_null();
    fl_method_call_respond_success(call, none, nullptr);
    return;
  }
  g_autoptr(FlValue) value =
      fl_value_new_uint8_list(reinterpret_cast<const uint8_t*>(buf), len);
  g_free(buf);
  fl_method_call_respond_success(call, value, nullptr);
}

static void clipboard_cb(FlMethodChannel* channel, FlMethodCall* call,
                         gpointer user_data) {
  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (g_strcmp0(method, "serial") == 0) {
    g_autoptr(FlValue) value = fl_value_new_int(clipboard_serial);
    fl_method_call_respond_success(call, value, nullptr);
  } else if (g_strcmp0(method, "kinds") == 0) {
    gtk_clipboard_request_targets(clipboard, clipboard_targets_cb,
                                  g_object_ref(call));
  } else if (g_strcmp0(method, "getImage") == 0) {
    gtk_clipboard_request_image(clipboard, clipboard_image_cb,
                                g_object_ref(call));
  } else if (g_strcmp0(method, "setImage") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_UINT8_LIST) {
    g_autoptr(GdkPixbufLoader) loader = gdk_pixbuf_loader_new_with_type("png", nullptr);
    gboolean ok = loader != nullptr &&
                  gdk_pixbuf_loader_write(loader, fl_value_get_uint8_list(args),
                                          fl_value_get_length(args), nullptr) &&
                  gdk_pixbuf_loader_close(loader, nullptr);
    GdkPixbuf* pixbuf = ok ? gdk_pixbuf_loader_get_pixbuf(loader) : nullptr;
    if (pixbuf != nullptr) {
      gtk_clipboard_set_image(clipboard, pixbuf);
      fl_method_call_respond_success(call, nullptr, nullptr);
    } else {
      fl_method_call_respond_error(call, "bad_image", "not a PNG", nullptr,
                                   nullptr);
    }
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // No system title bar: the app draws its own (window_manager, see
  // lib/core/desktop/desktop_window.dart). The title stays for the taskbar.
  gtk_window_set_title(window, "Postern");
  gtk_window_set_decorated(window, FALSE);

  // Window icon (X11 taskbars). GNOME on Wayland takes the icon from the
  // .desktop entry of the same id (installed by the Linux package).
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dir = g_path_get_dirname(exe);
    g_autofree gchar* icon = g_build_filename(
        dir, "data", "flutter_assets", "assets", "icon", "postern.png",
        nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

  gtk_window_set_default_size(window, 1440, 900);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  scale_watch_attach(window);

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->primary_selection = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.selfhold.postern/primary_selection", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->primary_selection, primary_selection_cb, nullptr, nullptr);

  self->clipboard = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.selfhold.postern/clipboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->clipboard, clipboard_cb,
                                            nullptr, nullptr);
  g_signal_connect(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), "owner-change",
                   G_CALLBACK(clipboard_owner_change_cb), nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->primary_selection);
  g_clear_object(&self->clipboard);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
