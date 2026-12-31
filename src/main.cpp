// Horizon : navigateur web sur QtWebEngine 6 embarqué.
#include <csignal>
#include <cstdio>
#include <cstring>
#include <dlfcn.h>
#include <execinfo.h>
#include <fcntl.h>
#include <sys/prctl.h>
#include <ucontext.h>
#include <unistd.h>

#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlPropertyMap>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>

static int tube[2];
static void demandeArret(int)
{
    const char c = 1;
    if (write(tube[1], &c, 1) < 0) _exit(0);
}

// En cas de plantage, écrire dans le journal où il s'est produit
static void plantage(int signal_, siginfo_t *info, void *contexte)
{
    void *pc = nullptr;
    const ucontext_t *uc = static_cast<ucontext_t *>(contexte);
#if defined(__aarch64__)
    pc = reinterpret_cast<void *>(uc->uc_mcontext.pc);
#elif defined(__x86_64__)
    pc = reinterpret_cast<void *>(uc->uc_mcontext.gregs[REG_RIP]);
#endif
    char fil[17] = "?";
    prctl(PR_GET_NAME, fil);
    Dl_info ou = {};
    const bool connu = pc && dladdr(pc, &ou) && ou.dli_fname;
    char ligne[512];
    std::snprintf(ligne, sizeof ligne, "[horizon] PLANTAGE signal %d, fil \"%s\", adresse %p, dans %s +0x%lx\n",
                  signal_, fil, info->si_addr, connu ? ou.dli_fname : "?",
                  connu ? static_cast<unsigned long>(static_cast<char *>(pc) - static_cast<char *>(ou.dli_fbase)) : 0UL);
    if (write(2, ligne, std::strlen(ligne)) > 0) {
        void *pile[48];
        backtrace_symbols_fd(pile, backtrace(pile, 48), 2);
    }
    signal(signal_, SIG_DFL);
    raise(signal_);
}

static void surveillerLesPlantages()
{
    static char pileDeSecours[1 << 16];
    stack_t pile = {};
    pile.ss_sp = pileDeSecours;
    pile.ss_size = sizeof pileDeSecours;
    sigaltstack(&pile, nullptr);

    void *essai[1];
    backtrace(essai, 1); // charge dès maintenant ce qu'il faut pour le relevé

    struct sigaction action = {};
    action.sa_sigaction = plantage;
    action.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESETHAND;
    for (int s : {SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE})
        sigaction(s, &action, nullptr);
}

int main(int argc, char *argv[])
{
    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    // Le nom du paquet : les dossiers autorisés par le confinement portent ce nom
    app.setOrganizationName("horizon.thierry");
    app.setApplicationName("horizon.thierry");

    // Fermeture demandée par le téléphone : quitter proprement, pour que le moteur
    // écrive les cookies récents (sans cela, une connexion toute fraîche est perdue)
    if (pipe2(tube, O_CLOEXEC) == 0) {
        auto *avis = new QSocketNotifier(tube[0], QSocketNotifier::Read, &app);
        QObject::connect(avis, &QSocketNotifier::activated, &app, [avis] {
            avis->setEnabled(false);
            QCoreApplication::quit();
        });
        for (int s : {SIGTERM, SIGINT, SIGHUP})
            std::signal(s, demandeArret);
    }

    const QString dossier = app.applicationDirPath() + "/../../..";
    QFontDatabase::addApplicationFont(dossier + "/polices/NotoColorEmoji.ttf");

    const QString donnees = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                            + "/horizon.thierry/web";
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
                          + "/horizon.thierry/web";
    QDir().mkpath(donnees);
    QDir().mkpath(cache);

    // Partagé entre la touche emoji du clavier et le panneau affiché par Main.qml
    QQmlPropertyMap panneau;
    panneau.insert("emoji", false);

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("Panneau", &panneau);
    engine.rootContext()->setContextProperty("dossierWeb", donnees);
    engine.rootContext()->setContextProperty("dossierCache", cache);
    engine.load(QUrl::fromLocalFile(dossier + "/qml/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    surveillerLesPlantages(); // après le chargement : le moteur web est alors initialisé
    return app.exec();
}
