// Prépare l'environnement du Qt 6 embarqué puis lance l'application.
// Le confinement d'Ubuntu Touch interdit readlink, tr ou awk aux applications :
// tout est fait ici, sans aucune commande externe.
#include <cerrno>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <string>
#include <sys/wait.h>
#include <unistd.h>

namespace fs = std::filesystem;

static volatile sig_atomic_t enCours = 0; // l'application lancée
static volatile sig_atomic_t arret = 0;   // fermeture demandée

static void transmettreArret(int s)
{
    arret = 1;
    if (enCours > 0)
        kill(enCours, s);
}

// L'application a tourné assez longtemps : un arrêt ensuite n'est pas un échec de démarrage
static bool a_fonctionne = false;

static std::string lire(const char *nom)
{
    const char *v = std::getenv(nom);
    return v ? v : "";
}

static void definir(const char *nom, const std::string &valeur)
{
    setenv(nom, valeur.c_str(), 1);
}

static bool surLeTelephone(const std::string &nom, const std::string &triplet)
{
    for (const std::string &base : {"/usr/lib/" + triplet, "/lib/" + triplet}) {
        std::error_code ec, ignore;
        if (fs::exists(base + "/" + nom, ignore))
            return true;
        for (fs::directory_iterator it(base, ec), fin; !ec && it != fin; it.increment(ec))
            if (it->is_directory(ignore) && fs::exists(it->path() / nom, ignore))
                return true;
    }
    return false;
}

static int essai(const std::string &programme, const char *plateforme, const char *rendu)
{
    std::cout << "[horizon] essai : plateforme=" << plateforme
              << " rendu=" << (rendu ? rendu : "opengl") << std::endl;
    definir("QT_QPA_PLATFORM", plateforme);
    if (rendu)
        definir("QT_QUICK_BACKEND", rendu);
    else
        unsetenv("QT_QUICK_BACKEND");

    const auto debut = std::chrono::steady_clock::now();
    const pid_t pid = fork();
    if (pid == 0) {
        execl(programme.c_str(), programme.c_str(), static_cast<char *>(nullptr));
        std::perror("[horizon] lancement impossible");
        _exit(127);
    }
    enCours = pid;
    int etat = 0;
    pid_t fini = -1;
    if (pid > 0)
        do
            fini = waitpid(pid, &etat, 0);
        while (fini < 0 && errno == EINTR);
    enCours = 0;
    if (fini < 0) {
        std::perror("[horizon] lancement impossible");
        return 1;
    }
    const int code = WIFEXITED(etat) ? WEXITSTATUS(etat) : 128 + WTERMSIG(etat);
    const auto duree = std::chrono::duration_cast<std::chrono::seconds>(
        std::chrono::steady_clock::now() - debut).count();
    a_fonctionne = duree >= 15;
    std::cout << "[horizon] fin de l'essai, code=" << code << " après " << duree << " s" << std::endl;
    return code;
}

int main()
{
    struct sigaction action = {};
    action.sa_handler = transmettreArret;
    for (int s : {SIGTERM, SIGINT, SIGHUP})
        sigaction(s, &action, nullptr);

    std::error_code ec;
    const fs::path bin = fs::read_symlink("/proc/self/exe", ec).parent_path(); // <app>/lib/<triplet>/bin
    if (ec) {
        std::cout << "[horizon] dossier de l'application introuvable : " << ec.message() << std::endl;
        return 1;
    }
    const std::string triplet = bin.parent_path().filename().string();
    const fs::path app = bin.parent_path().parent_path().parent_path();
    const std::string q = (app / "qt6").string();

    std::cout << "[horizon] application : " << app.string() << std::endl;
    for (const char *nom : {"WAYLAND_DISPLAY", "DISPLAY", "GRID_UNIT_PX", "LD_LIBRARY_PATH",
                            "EGL_PLATFORM", "HYBRIS_EGLPLATFORM", "QT_QPA_PLATFORM"})
        std::cout << "[horizon] " << nom << "=" << lire(nom) << std::endl;
    if (lire("WAYLAND_DISPLAY").empty() && fs::exists(lire("XDG_RUNTIME_DIR") + "/wayland-0", ec))
        definir("WAYLAND_DISPLAY", "wayland-0");

    // Bibliothèques graphiques et système : celles du téléphone d'abord, les nôtres si elles manquent
    std::string cache = lire("XDG_CACHE_HOME");
    if (cache.empty())
        cache = lire("HOME") + "/.cache";
    const fs::path secours = cache + "/horizon.thierry/lib-" + app.filename().string();
    fs::create_directories(secours, ec);
    if (ec)
        std::cout << "[horizon] cache inaccessible : " << ec.message() << std::endl;
    for (fs::directory_iterator it(q + "/secours", ec), fin; !ec && it != fin; it.increment(ec)) {
        const std::string nom = it->path().filename().string();
        if (surLeTelephone(nom, triplet))
            continue;
        std::error_code lien;
        fs::create_symlink(it->path(), secours / nom, lien); // échoue sans gravité s'il existe déjà
        std::cout << "[horizon] absent du téléphone, fourni : " << nom << std::endl;
    }

    std::string bibliotheques = q + "/lib:" + secours.string();
    if (!lire("LD_LIBRARY_PATH").empty())
        bibliotheques += ":" + lire("LD_LIBRARY_PATH");
    definir("LD_LIBRARY_PATH", bibliotheques);
    definir("QT_PLUGIN_PATH", q + "/plugins");
    definir("QML_IMPORT_PATH", q + "/qml");
    definir("QML2_IMPORT_PATH", q + "/qml");
    definir("QTWEBENGINEPROCESS_PATH", q + "/libexec/QtWebEngineProcess");
    definir("QTWEBENGINE_RESOURCES_PATH", q + "/resources");
    definir("QTWEBENGINE_LOCALES_PATH", q + "/locales");
    definir("QT_IM_MODULE", "qtvirtualkeyboard");
    // Le clavier intégré écrit ici : ~/.config lui est interdit, pas le dossier de l'application
    definir("XDG_CONFIG_HOME", lire("HOME") + "/.config/horizon.thierry");
    definir("QT_FORCE_STDERR_LOGGING", "1"); // pour que les messages de Qt apparaissent dans les logs
    definir("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1");
    definir("QTWEBENGINE_DISABLE_SANDBOX", "1");
    // Fond sombre pour les sites qui le proposent, et fonctions web encore expérimentales en Chromium 102
    definir("QTWEBENGINE_CHROMIUM_FLAGS",
            "--disable-gpu --blink-settings=preferredColorScheme=0 --touch-events=enabled "
            "--enable-experimental-web-platform-features "
            "--disable-features=UserAgentClientHint,ClientHintsUAFullVersion");
    // Dispositions du clavier : français et anglais, avec les touches langue et emoji
    definir("QT_VIRTUALKEYBOARD_LAYOUT_PATH", (app / "qml" / "clavier").string());

    double unite = std::atof(lire("GRID_UNIT_PX").c_str());
    if (unite <= 0)
        unite = 22;
    char echelle[16];
    std::snprintf(echelle, sizeof echelle, "%.2f", unite / 8);
    definir("QT_SCALE_FACTOR", echelle);

    for (const char *nom : {"QT_QPA_PLATFORMTHEME", "QT_QPA_PLATFORM_PLUGIN_PATH", "QT_STYLE_OVERRIDE",
                            "QT_QUICK_CONTROLS_STYLE", "QT_AUTO_SCREEN_SCALE_FACTOR"})
        unsetenv(nom);

    const std::string programme = (bin / "horizon").string();
    // Rendu logiciel d'abord : sur Pixel 3a, l'accélération n'arrive pas à créer de surface
    // Wayland ; l'application reste alors figée sans planter, donc sans passer à l'essai suivant
    for (const char *rendu : {"software", static_cast<const char *>(nullptr)})
        for (const char *plateforme : {"wayland", "xcb"})
        {
            // Les autres réglages ne servent que si le démarrage échoue : ni après une
            // fermeture, ni après un plantage en cours d'utilisation
            const int code = essai(programme, plateforme, rendu);
            if (code == 0 || arret)
                return 0;
            if (a_fonctionne)
                return code;
        }
    return 1;
}
