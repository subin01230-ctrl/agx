# Native idle-exit support for the AGX llama.cpp build (e3473aa).
# Sourced by build.sh, and bundled ahead of the Mac app's remote launcher.
agx_idle_diff() {
    cat <<'AGX_IDLE_PATCH'
--- a/tools/server/server-queue.cpp
+++ b/tools/server/server-queue.cpp
@@ -5,6 +5,8 @@

 #include <algorithm>
 #include <chrono>
+#include <cstdlib>
+#include <cstring>
 #include <thread>

 #define QUE_INF(fmt, ...) LOG_INF("que  %12.*s: " fmt, 12, __func__, __VA_ARGS__)
@@ -20,6 +22,15 @@
 //
 // server_queue
 //
+
+// Opt-in for the AGX launcher. Other llama-server launches retain native sleep semantics.
+static bool exit_on_idle() {
+    static const bool enabled = [] {
+        const char * value = std::getenv("AGX_EXIT_ON_IDLE");
+        return value != nullptr && std::strcmp(value, "1") == 0;
+    }();
+    return enabled;
+}

 static bool task_resets_idle_timer(server_task_type type) {
     return type != SERVER_TASK_TYPE_METRICS;
@@ -132,6 +143,9 @@
     std::unique_lock<std::mutex> lock(mutex_tasks);
     GGML_ASSERT(n_inflight > 0);
     n_inflight--;
+    if (n_inflight == 0 && exit_on_idle()) {
+        time_last_task = ggml_time_ms();
+    }
 }

 void server_queue::terminate() {
@@ -281,7 +295,10 @@
 }

 void server_queue::start_loop(int64_t idle_sleep_ms) {
-    time_last_task = ggml_time_ms();
+    {
+        std::unique_lock<std::mutex> lock(mutex_tasks);
+        time_last_task = ggml_time_ms();
+    }

     // spawn the worker thread used by yield_to_queue()
     GGML_ASSERT(!worker.thread.joinable() && "start_loop() is already running");
@@ -294,6 +311,9 @@
     auto should_sleep = [&]() -> bool {
         // caller must hold mutex_tasks
         if (idle_sleep_ms < 0 || n_inflight > 0) {
+            return false;
+        }
+        if (exit_on_idle() && (!queue_tasks_deferred.empty() || !queue_tasks_unhandled.empty())) {
             return false;
         }
         int64_t now = ggml_time_ms();
@@ -329,6 +349,11 @@

             // no tasks, check for sleeping state
             if (should_sleep()) {
+                if (exit_on_idle()) {
+                    QUE_INF("idle for %lld ms, shutting down\n", static_cast<long long>(idle_sleep_ms));
+                    running = false;
+                    break;
+                }
                 QUE_INF("%s", "entering sleeping state\n");
                 sleeping = true;
                 // Call order cb0 -> cb1 -> cb{N}
--- a/common/arg.cpp
+++ b/common/arg.cpp
@@ -3901,7 +3901,7 @@
     ).set_examples({LLAMA_EXAMPLE_SERVER}));
     add_opt(common_arg(
         {"--sleep-idle-seconds"}, "SECONDS",
-        string_format("number of seconds of idleness after which the server will sleep (default: %d; -1 = disabled)", params.sleep_idle_seconds),
+        string_format("number of seconds of idleness after which the server will sleep (AGX_EXIT_ON_IDLE=1: exit instead; default: %d; -1 = disabled)", params.sleep_idle_seconds),
         [](common_params & params, int value) {
             if (value == 0 || value < -1) {
                 throw std::invalid_argument("invalid value: cannot be 0 or less than -1");
AGX_IDLE_PATCH
}

agx_apply_idle_patch() {
    if agx_idle_diff | git -C /data/src/llama.cpp apply --reverse --check - 2>/dev/null; then
        return 0
    fi
    agx_idle_diff | git -C /data/src/llama.cpp apply --check - || return 1
    agx_idle_diff | git -C /data/src/llama.cpp apply -
}
