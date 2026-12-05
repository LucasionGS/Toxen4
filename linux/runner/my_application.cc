#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include <cstring>

#include "flutter/generated_plugin_registrant.h"

// Single instance (DSK-04) and toxen:// links (DL-02). The app is a unique
// GApplication: a second launch finds the first on the session bus, hands it
// its arguments through the "forward" action and exits. The first instance
// focuses its window and passes the arguments to Dart over this channel.
//
// getLaunchArguments  Dart -> runner: this launch's arguments. Launches
//                     forwarded before Dart asked follow right after it
// forwardArguments    runner -> Dart: one forwarded launch (list of strings)
static constexpr char kInstanceChannel[] = "dev.ionnet.toxen/instance";
static constexpr char kForwardAction[] = "forward";
// Set to run a separate copy beside a running Toxen (the tool checks)
static constexpr char kMultiInstanceVariable[] = "TOXEN_MULTI_INSTANCE";

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  // This launch's arguments, file paths made absolute (char* each)
  GPtrArray* launch_arguments;
  // Forwarded launches that arrived before Dart asked (GVariant "as" each)
  GPtrArray* pending_forwards;
  gboolean dart_ready;
  GtkWindow* window;
  FlMethodChannel* instance_channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Returns `value` as valid UTF-8 (D-Bus strings and Dart need it), taking
// ownership of it, or nullptr when it can't be converted.
static gchar* take_utf8(gchar* value) {
  if (g_utf8_validate(value, -1, nullptr)) return value;
  gchar* converted = g_filename_to_utf8(value, -1, nullptr, nullptr, nullptr);
  g_free(value);
  return converted;
}

// Makes file arguments absolute, since the instance that handles them may run
// in another folder. Links and options stay as they are. An argument that
// isn't valid UTF-8 and can't be converted is dropped.
static GPtrArray* resolve_arguments(char** arguments) {
  GPtrArray* resolved = g_ptr_array_new_with_free_func(g_free);
  for (char** argument = arguments;
       argument != nullptr && *argument != nullptr; argument++) {
    const char* value = *argument;
    if (value[0] == '\0') continue;
    gchar* argument_value =
        (value[0] == '-' || strstr(value, "://") != nullptr)
            ? g_strdup(value)
            : g_canonicalize_filename(value, nullptr);
    argument_value = take_utf8(argument_value);
    if (argument_value != nullptr) g_ptr_array_add(resolved, argument_value);
  }
  return resolved;
}

// Sends one forwarded launch (a GVariant "as") to Dart.
static void send_forward(MyApplication* self, GVariant* arguments) {
  g_autoptr(FlValue) list = fl_value_new_list();
  GVariantIter iter;
  const char* value = nullptr;
  g_variant_iter_init(&iter, arguments);
  while (g_variant_iter_next(&iter, "&s", &value)) {
    fl_value_append_take(list, fl_value_new_string(value));
  }
  fl_method_channel_invoke_method(self->instance_channel, "forwardArguments",
                                  list, nullptr, nullptr, nullptr);
}

// The "forward" action, activated over D-Bus by a second launch.
static void forward_activated(GSimpleAction* action, GVariant* parameter,
                              gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  g_message("Another launch passed %zu argument(s) to this instance.",
            parameter != nullptr ? g_variant_n_children(parameter) : 0);
  if (self->window != nullptr) gtk_window_present(self->window);
  if (parameter == nullptr) return;
  if (self->dart_ready && self->instance_channel != nullptr) {
    send_forward(self, parameter);
  } else {
    g_ptr_array_add(self->pending_forwards, g_variant_ref(parameter));
  }
}

// Calls from Dart on the instance channel.
static void instance_method_call_cb(FlMethodChannel* channel,
                                    FlMethodCall* method_call,
                                    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  g_autoptr(FlMethodResponse) response = nullptr;
  const gboolean is_launch = strcmp(method, "getLaunchArguments") == 0;
  if (is_launch) {
    g_autoptr(FlValue) list = fl_value_new_list();
    for (guint i = 0; i < self->launch_arguments->len; i++) {
      fl_value_append_take(
          list, fl_value_new_string(
                    static_cast<const char*>(self->launch_arguments->pdata[i])));
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(list));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(method_call, response, &error)) {
    g_warning("Failed to answer %s: %s", method, error->message);
  }
  if (!is_launch || self->dart_ready) return;
  // Launches forwarded during startup follow the launch arguments
  self->dart_ready = TRUE;
  for (guint i = 0; i < self->pending_forwards->len; i++) {
    send_forward(self,
                 static_cast<GVariant*>(self->pending_forwards->pdata[i]));
  }
  g_ptr_array_set_size(self->pending_forwards, 0);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  // Activated again (such as by `gapplication launch`): show the one window
  if (self->window != nullptr) {
    gtk_window_present(self->window);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);
  self->window = window;
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&self->window));

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "Toxen");

  // Desktops find the icon through the installed .desktop file, which a
  // tarball or a dev build doesn't have, so the window carries the logo too:
  // the Flutter asset in the bundle next to the executable. A missing file
  // only leaves the window without an icon.
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable != nullptr) {
    g_autofree gchar* bundle = g_path_get_dirname(executable);
    g_autofree gchar* icon = g_build_filename(
        bundle, "data", "flutter_assets", "assets", "images", "tox128.png",
        nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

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

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->instance_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kInstanceChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->instance_channel, instance_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  self->launch_arguments = resolve_arguments(self->dart_entrypoint_arguments);

  // Without a session bus this registers as a lone instance
  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  if (g_application_get_is_remote(application)) {
    // Toxen already runs: hand it this launch and exit
    GVariant* forwarded = g_variant_new_strv(
        reinterpret_cast<const gchar* const*>(self->launch_arguments->pdata),
        self->launch_arguments->len);
    g_action_group_activate_action(G_ACTION_GROUP(application), kForwardAction,
                                   forwarded);
    GDBusConnection* connection =
        g_application_get_dbus_connection(application);
    if (connection != nullptr) {
      g_dbus_connection_flush_sync(connection, nullptr, nullptr);
    }
    g_message("Toxen is already running; passed this launch to it.");
    *exit_status = 0;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);

  // Only the primary instance runs startup. A second launch activates this
  // action over D-Bus
  g_autoptr(GSimpleAction) forward =
      g_simple_action_new(kForwardAction, G_VARIANT_TYPE_STRING_ARRAY);
  g_signal_connect(forward, "activate", G_CALLBACK(forward_activated),
                   application);
  g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(forward));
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
  g_clear_pointer(&self->launch_arguments, g_ptr_array_unref);
  g_clear_pointer(&self->pending_forwards, g_ptr_array_unref);
  g_clear_object(&self->instance_channel);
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

static void my_application_init(MyApplication* self) {
  self->pending_forwards = g_ptr_array_new_with_free_func(
      reinterpret_cast<GDestroyNotify>(g_variant_unref));
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  // Unique unless asked otherwise, so a second launch reaches this one
  const GApplicationFlags flags = g_getenv(kMultiInstanceVariable) != nullptr
                                      ? G_APPLICATION_NON_UNIQUE
                                      : static_cast<GApplicationFlags>(0);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     flags, nullptr));
}
