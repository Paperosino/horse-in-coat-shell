#pragma once

#include <atomic>
#include <cerrno>
#include <cstdlib>
#include <fcntl.h>
#include <poll.h>
#include <string>
#include <string_view>
#include <sys/eventfd.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>
#include <hyprutils/os/FileDescriptor.hpp>
#include <nlohmann/json.hpp>

// The compositor may run without the QML shell. Keep input/render callbacks
// independent of file I/O, including the disabled path on every mouse move.
class MotionSettings {
    using FD = Hyprutils::OS::CFileDescriptor;
    using Json = nlohmann::json;

    std::atomic_bool m_enabled = false;
    std::jthread m_worker;

    static bool allows(const std::string& path, bool layout) {
        try {
            FD file{open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NONBLOCK)};
            if (!file.isValid()) return !layout && errno == ENOENT;
            struct stat st{};
            if (fstat(file.get(), &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > 1024 * 1024)
                return false;
            std::string bytes(st.st_size, '\0');
            if (read(file.get(), bytes.data(), bytes.size()) != st.st_size) return false;
            const auto data = Json::parse(bytes);
            if (layout)
                return data.value("mode", "scrolling") == "stacking" && data.value("stackFocusMotion", "expressive") != "off";
            return !data.value("appearance", Json::object()).value("reducedMotion", false);
        } catch (...) {
            return false;
        }
    }

    void watch(std::stop_token stop, const std::string& base) {
        const auto dir = base + "/hics";
        FD notify{inotify_init1(IN_NONBLOCK | IN_CLOEXEC)}, wake{eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC)};
        if (!notify.isValid() || !wake.isValid()) return;
        std::stop_callback cancel(stop, [&] {
            while (eventfd_write(wake.get(), 1) < 0 && errno == EINTR) {}
        });
        // Watch parent directories, since hics saves by rename. Reattach
        // after creation, migration or replacement of the hics directory.
        constexpr auto changes = IN_MOVED_TO | IN_MOVED_FROM | IN_DELETE | IN_CREATE;
        const int parent = inotify_add_watch(notify.get(), base.c_str(), changes | IN_ONLYDIR);
        const auto attach = [&] {
            return inotify_add_watch(notify.get(), dir.c_str(), changes | IN_CLOSE_WRITE | IN_ONLYDIR);
        };
        int folder = attach();
        if (parent < 0 && folder < 0) return;
        bool layout = false, appearance = false;
        bool updateLayout = true, updateAppearance = true;
        pollfd fds[] = {{notify.get(), POLLIN, 0}, {wake.get(), POLLIN, 0}};
        while (!stop.stop_requested()) {
            if (updateLayout) layout = folder >= 0 && allows(dir + "/layouts.json", true);
            if (updateAppearance) appearance = folder >= 0 && allows(dir + "/shell.json", false);
            m_enabled = layout && appearance;
            updateLayout = updateAppearance = false;
            if (poll(fds, 2, -1) < 0) {
                if (errno == EINTR) continue;
                break;
            }
            if (fds[1].revents || !(fds[0].revents & POLLIN)) break;
            alignas(inotify_event) char batch[8192];
            const auto count = read(notify.get(), batch, sizeof(batch));
            if (count < 0 && (errno == EAGAIN || errno == EINTR)) continue;
            if (count <= 0) break;
            bool reattach = false;
            for (ssize_t pos = 0; pos < count;) {
                const auto& event = *reinterpret_cast<const inotify_event*>(batch + pos);
                pos += sizeof(event) + event.len;
                const std::string_view name = event.len ? event.name : "";
                if ((event.mask & IN_Q_OVERFLOW) || (event.wd == parent && name == "hics") ||
                    (event.wd == folder && (event.mask & IN_IGNORED))) reattach = true;
                if (event.wd != folder || (event.mask & IN_CREATE)) continue;
                if (name == "layouts.json") updateLayout = true;
                if (name == "shell.json") updateAppearance = true;
            }
            if (reattach) {
                const int next = attach();
                if (folder >= 0 && folder != next) inotify_rm_watch(notify.get(), folder);
                folder = next;
                updateLayout = updateAppearance = true;
            }
        }
        m_enabled = false;
    }

  public:
    bool enabled() const { return m_enabled.load(std::memory_order_relaxed); }

    void start() {
        const char* xdg = std::getenv("XDG_CONFIG_HOME");
        const char* home = std::getenv("HOME");
        if ((!xdg || !*xdg) && (!home || !*home)) return;
        const std::string base = xdg && *xdg ? xdg : std::string(home) + "/.config";
        try {
            m_worker = std::jthread([this, base](std::stop_token stop) {
                try { watch(stop, base); }
                catch (...) { m_enabled = false; }
            });
        } catch (const std::system_error&) {
            // If the process cannot start a watcher, leave optional effects off.
            m_enabled = false;
        }
    }
    void stop() { m_worker = {}; }
};
