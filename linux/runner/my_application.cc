#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#ifdef HAVE_WEBKIT2GTK
#include <webkit2/webkit2.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
#ifdef HAVE_WEBKIT2GTK
  GtkWidget* fixed_layer;
  GtkWidget* webview;
  FlMethodChannel* webview_channel;
  gchar* current_url;
#endif
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

#ifdef HAVE_WEBKIT2GTK
static void on_webkit_js_message(WebKitUserContentManager* manager,
                                 WebKitJavascriptResult* js_result,
                                 gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (!self->webview_channel) return;
  JSCValue* value = webkit_javascript_result_get_js_value(js_result);
  if (!value) return;
  gchar* msg = jsc_value_to_string(value);
  if (msg) {
    g_autoptr(FlValue) arg = fl_value_new_string(msg);
    fl_method_channel_invoke_method(self->webview_channel, "onJsMessage", arg,
                                    nullptr, nullptr, nullptr);
    g_free(msg);
  }
}

static void on_webkit_load_changed(WebKitWebView* webview,
                                   WebKitLoadEvent load_event,
                                   gpointer user_data) {
  if (load_event == WEBKIT_LOAD_FINISHED) {
    MyApplication* self = MY_APPLICATION(user_data);
    if (self->webview_channel) {
      fl_method_channel_invoke_method(self->webview_channel, "onPageFinished",
                                      nullptr, nullptr, nullptr, nullptr);
    }
  }
}

static void ensure_linux_webview(MyApplication* self) {
  if (self->webview) return;

  WebKitUserContentManager* ucm = webkit_user_content_manager_new();
  webkit_user_content_manager_register_script_message_handler(
      ucm, "ourSpaceBridge");
  g_signal_connect(ucm, "script-message-received::ourSpaceBridge",
                   G_CALLBACK(on_webkit_js_message), self);

  self->webview = webkit_web_view_new_with_user_content_manager(ucm);
  g_object_unref(ucm);

  WebKitSettings* settings =
      webkit_web_view_get_settings(WEBKIT_WEB_VIEW(self->webview));
  webkit_settings_set_enable_javascript(settings, TRUE);
  webkit_settings_set_enable_webgl(settings, TRUE);
  webkit_settings_set_hardware_acceleration_policy(
      settings, WEBKIT_HARDWARE_ACCELERATION_POLICY_ALWAYS);

  g_signal_connect(self->webview, "load-changed",
                   G_CALLBACK(on_webkit_load_changed), self);

  gtk_fixed_put(GTK_FIXED(self->fixed_layer), self->webview, 0, 0);
  gtk_widget_hide(self->webview);
}

static void handle_linux_webview_call(FlMethodChannel* channel,
                                      FlMethodCall* method_call,
                                      gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (g_strcmp0(method, "isAvailable") == 0) {
    g_autoptr(FlValue) res = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, res, nullptr);
    return;
  }

  if (g_strcmp0(method, "show") == 0 && args &&
      fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    ensure_linux_webview(self);
    FlValue* url_val = fl_value_lookup_string(args, "url");
    FlValue* x_val = fl_value_lookup_string(args, "x");
    FlValue* y_val = fl_value_lookup_string(args, "y");
    FlValue* w_val = fl_value_lookup_string(args, "w");
    FlValue* h_val = fl_value_lookup_string(args, "h");

    gint x = x_val ? (gint)fl_value_get_float(x_val) : 0;
    gint y = y_val ? (gint)fl_value_get_float(y_val) : 0;
    gint w = w_val ? (gint)fl_value_get_float(w_val) : 320;
    gint h = h_val ? (gint)fl_value_get_float(h_val) : 300;
    if (w < 10) w = 10;
    if (h < 10) h = 10;

    gtk_fixed_move(GTK_FIXED(self->fixed_layer), self->webview, x, y);
    gtk_widget_set_size_request(self->webview, w, h);
    gtk_widget_show(self->webview);

    if (url_val && fl_value_get_type(url_val) == FL_VALUE_TYPE_STRING) {
      const gchar* url = fl_value_get_string(url_val);
      if (!self->current_url || g_strcmp0(self->current_url, url) != 0) {
        g_free(self->current_url);
        self->current_url = g_strdup(url);
        webkit_web_view_load_uri(WEBKIT_WEB_VIEW(self->webview), url);
      }
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (g_strcmp0(method, "updateRect") == 0 && args &&
      fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
    if (self->webview) {
      FlValue* x_val = fl_value_lookup_string(args, "x");
      FlValue* y_val = fl_value_lookup_string(args, "y");
      FlValue* w_val = fl_value_lookup_string(args, "w");
      FlValue* h_val = fl_value_lookup_string(args, "h");

      gint x = x_val ? (gint)fl_value_get_float(x_val) : 0;
      gint y = y_val ? (gint)fl_value_get_float(y_val) : 0;
      gint w = w_val ? (gint)fl_value_get_float(w_val) : 320;
      gint h = h_val ? (gint)fl_value_get_float(h_val) : 300;
      if (w < 10) w = 10;
      if (h < 10) h = 10;

      gtk_fixed_move(GTK_FIXED(self->fixed_layer), self->webview, x, y);
      gtk_widget_set_size_request(self->webview, w, h);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (g_strcmp0(method, "hide") == 0) {
    if (self->webview) {
      gtk_widget_hide(self->webview);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (g_strcmp0(method, "evalJs") == 0 && args &&
      fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    if (self->webview) {
      const gchar* script = fl_value_get_string(args);
      webkit_web_view_evaluate_javascript(WEBKIT_WEB_VIEW(self->webview),
                                          script, -1, nullptr, nullptr, nullptr,
                                          nullptr, nullptr);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}
#endif

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "OUR SPACE");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "OUR SPACE");
  }

  gtk_window_set_default_size(window, 1200, 800);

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
#ifdef HAVE_WEBKIT2GTK
  GtkWidget* overlay = gtk_overlay_new();
  gtk_widget_show(overlay);
  gtk_container_add(GTK_CONTAINER(overlay), GTK_WIDGET(view));
  self->fixed_layer = gtk_fixed_new();
  gtk_widget_show(self->fixed_layer);
  gtk_overlay_add_overlay(GTK_OVERLAY(overlay), self->fixed_layer);
  gtk_container_add(GTK_CONTAINER(window), overlay);

  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->webview_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), "our_space/linux_webview",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->webview_channel, handle_linux_webview_call, self, nullptr);
#else
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
#endif

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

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
#ifdef HAVE_WEBKIT2GTK
  g_clear_pointer(&self->current_url, g_free);
  g_clear_object(&self->webview_channel);
#endif
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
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
