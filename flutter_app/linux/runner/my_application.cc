#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <libayatana-appindicator/app-indicator.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* main_window;
  FlMethodChannel* window_channel;
  FlMethodChannel* tray_channel;
  AppIndicator* tray_indicator;
  GtkWidget* tray_menu;
  bool tray_menu_updating;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static int get_int_arg(FlValue* args, const char* key, int fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val == nullptr) {
    return fallback;
  }
  if (fl_value_get_type(val) == FL_VALUE_TYPE_INT) {
    return static_cast<int>(fl_value_get_int(val));
  }
  if (fl_value_get_type(val) == FL_VALUE_TYPE_FLOAT) {
    return static_cast<int>(fl_value_get_float(val));
  }
  return fallback;
}

static bool get_bool_arg(FlValue* args, const char* key, bool fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_BOOL) {
    return fl_value_get_bool(val);
  }
  return fallback;
}

static const char* get_string_arg(FlValue* args, const char* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val != nullptr && fl_value_get_type(val) == FL_VALUE_TYPE_STRING) {
    return fl_value_get_string(val);
  }
  return nullptr;
}

static void on_tray_menu_item_activate(GtkMenuItem* menu_item,
                                       gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->tray_menu_updating || self->tray_channel == nullptr) {
    return;
  }
  const char* item_id = static_cast<const char*>(
      g_object_get_data(G_OBJECT(menu_item), "swh-tray-id"));
  if (item_id == nullptr) {
    return;
  }
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "id", fl_value_new_string(item_id));
  fl_method_channel_invoke_method(self->tray_channel, "onMenuItemClick", args,
                                  nullptr, nullptr, nullptr);
}

G_GNUC_BEGIN_IGNORE_DEPRECATIONS
static void ensure_tray_indicator(MyApplication* self) {
  if (self->tray_indicator != nullptr) {
    return;
  }
  self->tray_indicator = app_indicator_new(
      "switchhosts-flutter", "network-workgroup",
      APP_INDICATOR_CATEGORY_APPLICATION_STATUS);
  app_indicator_set_title(self->tray_indicator, "SwitchHosts");
  app_indicator_set_status(self->tray_indicator, APP_INDICATOR_STATUS_ACTIVE);
}

static void tray_method_call_cb(FlMethodChannel* channel,
                                FlMethodCall* method_call,
                                gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;

  if (g_strcmp0(method, "setTitle") == 0) {
    ensure_tray_indicator(self);
    const char* title = get_string_arg(args, "title");
    app_indicator_set_label(self->tray_indicator, title != nullptr ? title : "",
                            "");
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "setMenu") == 0) {
    ensure_tray_indicator(self);
    FlValue* items =
        (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP)
            ? fl_value_lookup_string(args, "items")
            : nullptr;

    GtkWidget* menu = gtk_menu_new();
    self->tray_menu_updating = true;

    if (items != nullptr && fl_value_get_type(items) == FL_VALUE_TYPE_LIST) {
      const size_t count = fl_value_get_length(items);
      for (size_t i = 0; i < count; ++i) {
        FlValue* entry = fl_value_get_list_value(items, i);
        if (entry == nullptr || fl_value_get_type(entry) != FL_VALUE_TYPE_MAP) {
          continue;
        }
        const char* type = get_string_arg(entry, "type");
        const char* id = get_string_arg(entry, "id");
        const char* label = get_string_arg(entry, "label");
        const bool checked = get_bool_arg(entry, "checked", false);
        const bool enabled = get_bool_arg(entry, "enabled", true);

        GtkWidget* menu_item = nullptr;
        if (type != nullptr && g_strcmp0(type, "separator") == 0) {
          menu_item = gtk_separator_menu_item_new();
        } else if (type != nullptr && g_strcmp0(type, "checkbox") == 0) {
          menu_item =
              gtk_check_menu_item_new_with_label(label != nullptr ? label : "");
          gtk_check_menu_item_set_active(GTK_CHECK_MENU_ITEM(menu_item),
                                         checked ? TRUE : FALSE);
        } else {
          menu_item =
              gtk_menu_item_new_with_label(label != nullptr ? label : "");
        }

        gtk_widget_set_sensitive(menu_item, enabled ? TRUE : FALSE);
        if (id != nullptr &&
            !(type != nullptr && g_strcmp0(type, "separator") == 0)) {
          g_object_set_data_full(G_OBJECT(menu_item), "swh-tray-id",
                                 g_strdup(id), g_free);
          g_signal_connect(menu_item, "activate",
                           G_CALLBACK(on_tray_menu_item_activate), self);
        }
        gtk_menu_shell_append(GTK_MENU_SHELL(menu), menu_item);
      }
    }

    self->tray_menu_updating = false;
    gtk_widget_show_all(menu);
    app_indicator_set_menu(self->tray_indicator, GTK_MENU(menu));
    if (self->tray_menu != nullptr) {
      g_object_unref(self->tray_menu);
    }
    self->tray_menu = GTK_WIDGET(g_object_ref_sink(menu));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "setVisible") == 0) {
    if (self->tray_indicator != nullptr) {
      const bool visible = get_bool_arg(args, "visible", true);
      app_indicator_set_status(self->tray_indicator,
                               visible ? APP_INDICATOR_STATUS_ACTIVE
                                       : APP_INDICATOR_STATUS_PASSIVE);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}
G_GNUC_END_IGNORE_DEPRECATIONS

static void window_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  GtkWindow* window = self->main_window;
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;
  if (g_strcmp0(method, "quit") == 0) {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    fl_method_call_respond(method_call, response, nullptr);
    g_application_quit(G_APPLICATION(self));
    return;
  }

  if (window == nullptr) {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    fl_method_call_respond(method_call, response, nullptr);
    return;
  }

  if (g_strcmp0(method, "configure") == 0) {
    const char* title = get_string_arg(args, "title");
    if (title != nullptr) {
      gtk_window_set_title(window, title);
    }
    const int min_w = get_int_arg(args, "minWidth", 640);
    const int min_h = get_int_arg(args, "minHeight", 400);
    gtk_widget_set_size_request(GTK_WIDGET(window), min_w, min_h);

    const int width = get_int_arg(args, "width", 860);
    const int height = get_int_arg(args, "height", 560);
    gtk_window_resize(window, width, height);
    gtk_window_set_position(window, GTK_WIN_POS_CENTER);

    const bool hide_at_launch = get_bool_arg(args, "hideAtLaunch", false);
    if (hide_at_launch) {
      gtk_widget_hide(GTK_WIDGET(window));
    } else {
      gtk_widget_show(GTK_WIDGET(window));
      gtk_window_present(window);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "setTitle") == 0) {
    const char* title = get_string_arg(args, "title");
    if (title != nullptr) {
      gtk_window_set_title(window, title);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "show") == 0) {
    gtk_widget_show(GTK_WIDGET(window));
    gtk_window_present(window);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "hide") == 0) {
    gtk_widget_hide(GTK_WIDGET(window));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "focus") == 0) {
    gtk_window_present(window);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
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
  self->main_window = window;
  gtk_window_set_default_size(window, 860, 560);
  gtk_widget_set_size_request(GTK_WIDGET(window), 640, 400);
  gtk_window_set_title(window, "SwitchHosts");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();

  self->window_channel =
      fl_method_channel_new(messenger, "switchhosts/window",
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->window_channel, window_method_call_cb, self, nullptr);

  self->tray_channel =
      fl_method_channel_new(messenger, "switchhosts/tray",
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->tray_channel, tray_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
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
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->window_channel);
  g_clear_object(&self->tray_channel);
  g_clear_object(&self->tray_menu);
  g_clear_object(&self->tray_indicator);
  self->main_window = nullptr;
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

static void my_application_init(MyApplication* self) {
  self->main_window = nullptr;
  self->window_channel = nullptr;
  self->tray_channel = nullptr;
  self->tray_indicator = nullptr;
  self->tray_menu = nullptr;
  self->tray_menu_updating = false;
}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
