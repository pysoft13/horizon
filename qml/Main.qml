// Horizon : navigateur web pour Ubuntu Touch, sur QtWebEngine 6 embarqué
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtWebEngine
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Settings
import Qt.labs.settings

Window {
    id: root
    visible: true
    visibility: Window.FullScreen
    width: Screen.width
    height: Screen.height
    title: "Horizon"
    color: "#000000"

    property int currentTab: 0
    readonly property string defaultHome: "https://www.google.com"
    property bool isBookmarked: false
    property bool useDesktopUA: false
    property real zoomLevel: 0.9
    property bool barShown: false
    property bool videoPleinEcran: false
    readonly property bool panneauOuvert: tabsView.ouvert || actionsSheet.ouvert || bookmarksSheet.ouvert || addressSheet.ouvert

    Settings {
        id: reglages
        property string favoris: "[]"
        property real zoom: 0.9
        property string langue: "fr_FR"
    }

    ListModel { id: tabModel }
    ListModel { id: bookmarksModel }

    // Élément touché sans prendre le focus : le clavier reste ouvert pendant l'appui
    component Icone: Item {
        id: icone
        property alias text: libelle.text
        property alias color: libelle.color
        property alias taille: libelle.font.pixelSize
        signal appui()
        implicitWidth: 32
        implicitHeight: 40
        Text { id: libelle; anchors.centerIn: parent; color: "#0a84ff"; font.pixelSize: 20 }
        MouseArea { anchors.fill: parent; onClicked: icone.appui() }
    }

    component Bouton: Rectangle {
        id: bouton
        property alias text: etiquette.text
        property bool principal: false
        signal appui()
        implicitHeight: 44
        radius: 12
        color: zone.pressed ? "#48484a" : (principal ? "#0a84ff" : "#2c2c2e")
        Text { id: etiquette; anchors.centerIn: parent; color: "white"; font.pixelSize: 15 }
        MouseArea { id: zone; anchors.fill: parent; onClicked: bouton.appui() }
    }

    function focusWeb() {
        if (!panneauOuvert) webView.forceActiveFocus()
    }

    function hostOf(u) {
        if (!u) return ""
        var s = String(u)
        var m = s.match(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^\/:?#]+)/)
        if (m && m[1].length > 0) return m[1]
        return s
    }

    function normalizeUrl(t) {
        var s = String(t).trim()
        if (s.length === 0) return defaultHome
        if (/^(https?|file|data|about|chrome):/i.test(s)) return s
        if (s.indexOf(".") !== -1 && s.indexOf(" ") === -1) return "https://" + s
        return "https://www.google.com/search?q=" + encodeURIComponent(s)
    }

    function switchTab(i) {
        if (i < 0 || i >= tabModel.count) return
        closeTabs()
        if (i === currentTab) return
        currentTab = i
        webView.url = tabModel.get(i).url
    }

    function newTab() {
        tabModel.append({ url: defaultHome, title: "Google" })
        currentTab = tabModel.count - 1
        webView.url = defaultHome
        openAddress()
        addrField.text = ""
    }

    function closeTab(i) {
        if (tabModel.count <= 1) {
            tabModel.setProperty(0, "url", defaultHome)
            tabModel.setProperty(0, "title", "Google")
            currentTab = 0
            webView.url = defaultHome
            return
        }
        var actif = (i === currentTab)
        tabModel.remove(i)
        if (i < currentTab) currentTab -= 1
        else if (actif) {
            currentTab = Math.min(currentTab, tabModel.count - 1)
            webView.url = tabModel.get(currentTab).url
        }
    }

    function duplicateTab() {
        tabModel.append({ url: webView.url.toString(), title: webView.title })
        currentTab = tabModel.count - 1
    }

    function copyText(t) {
        clipboardInput.text = String(t)
        clipboardInput.selectAll()
        clipboardInput.copy()
    }

    TextInput {
        id: clipboardInput
        width: 1; height: 1
        x: -10; y: -10
        opacity: 0
        activeFocusOnPress: false
    }

    function loadBookmarks() {
        bookmarksModel.clear()
        var arr = []
        try { arr = JSON.parse(reglages.favoris) } catch (e) { arr = [] }
        if (!Array.isArray(arr)) arr = []
        for (var i = 0; i < arr.length; i++) bookmarksModel.append(arr[i])
        updateBookmarkState()
    }

    function saveBookmarks() {
        var arr = []
        for (var i = 0; i < bookmarksModel.count; i++)
            arr.push({ title: bookmarksModel.get(i).title, url: bookmarksModel.get(i).url })
        reglages.favoris = JSON.stringify(arr)
    }

    function updateBookmarkState() {
        var u = webView.url.toString()
        var found = false
        for (var i = 0; i < bookmarksModel.count; i++) {
            if (bookmarksModel.get(i).url === u) { found = true; break }
        }
        isBookmarked = found
    }

    function toggleBookmark() {
        var u = webView.url.toString()
        if (u === "about:blank" || u === "") return
        for (var i = 0; i < bookmarksModel.count; i++) {
            if (bookmarksModel.get(i).url === u) {
                bookmarksModel.remove(i)
                saveBookmarks(); updateBookmarkState(); return
            }
        }
        var t = webView.title.length > 0 ? webView.title : hostOf(u)
        bookmarksModel.append({ title: t, url: u })
        saveBookmarks(); updateBookmarkState()
    }

    function applyZoom(z) {
        var nz = Math.round(z * 10) / 10
        if (nz < 0.5) nz = 0.5
        if (nz > 2.0) nz = 2.0
        zoomLevel = nz
        webView.zoomFactor = nz
        reglages.zoom = nz
    }

    function goHome() {
        addressSheet.ouvert = false; actionsSheet.ouvert = false
        bookmarksSheet.ouvert = false; tabsView.ouvert = false
        webView.url = defaultHome
        if (currentTab >= 0 && currentTab < tabModel.count) {
            tabModel.setProperty(currentTab, "url", defaultHome)
            tabModel.setProperty(currentTab, "title", "Google")
        }
        focusWeb()
    }

    function openAddress() {
        tabsView.ouvert = false; actionsSheet.ouvert = false; bookmarksSheet.ouvert = false
        var u = webView.url.toString()
        addrField.text = (u === "about:blank" || u === "") ? "" : u
        addressSheet.ouvert = true
        addrField.forceActiveFocus()
        addrField.selectAll()
        Qt.inputMethod.show()
    }

    function closeAddress() {
        addrField.focus = false
        Qt.inputMethod.hide()
        addressSheet.ouvert = false
        focusWeb()
    }

    function goFromAddress() {
        var t = addrField.text.trim()
        if (t.length === 0) { closeAddress(); return }
        webView.url = normalizeUrl(t)
        closeAddress()
    }

    function openTabs() {
        Qt.inputMethod.hide()
        tabsView.ouvert = true
    }

    function closeTabs() {
        tabsView.ouvert = false
        focusWeb()
    }

    function openActions(list) {
        Qt.inputMethod.hide()
        actionsSheet.actions = list
        actionsSheet.ouvert = true
    }

    function closeActions() {
        actionsSheet.ouvert = false
        focusWeb()
    }

    function openBookmarks() {
        Qt.inputMethod.hide()
        bookmarksSheet.ouvert = true
    }

    function closeBookmarks() {
        bookmarksSheet.ouvert = false
        focusWeb()
    }

    function openShare() {
        openActions([
            { icon: "⧉", label: "Copier le lien", id: "copylink" },
            { icon: "＋", label: "Ouvrir dans un nouvel onglet", id: "duplicatetab" }
        ])
    }

    function openMenu() {
        var list = []
        list.push({ icon: "🔍", label: "Saisir une adresse ou rechercher", id: "address" })
        if (webView.loading) list.push({ icon: "✕", label: "Arrêter le chargement", id: "stop" })
        else list.push({ icon: "↻", label: "Recharger", id: "reload" })
        list.push({ icon: "＋", label: "Nouvel onglet", id: "newtab" })
        if (tabModel.count > 1) list.push({ icon: "×", label: "Fermer l'onglet", id: "closetab" })
        list.push({ icon: "⧉", label: "Copier le lien", id: "copylink" })
        list.push({ icon: isBookmarked ? "★" : "☆", label: isBookmarked ? "Retirer des favoris" : "Ajouter aux favoris", id: "togglebookmark" })
        list.push({ icon: "☰", label: "Afficher les favoris", id: "showbookmarks" })
        list.push({ icon: useDesktopUA ? "📱" : "🖥", label: useDesktopUA ? "Version mobile du site" : "Version bureau du site", id: "desktopua" })
        list.push({ icon: "＋", label: "Agrandir (" + Math.round(zoomLevel * 100) + "%)", id: "zoomin" })
        list.push({ icon: "−", label: "Rétrécir (" + Math.round(zoomLevel * 100) + "%)", id: "zoomout" })
        openActions(list)
    }

    function dispatchAction(id) {
        closeActions()
        switch (id) {
        case "address": openAddress(); break
        case "stop": webView.stop(); break
        case "reload": webView.reload(); break
        case "newtab": newTab(); break
        case "closetab": closeTab(currentTab); break
        case "copylink": copyText(webView.url.toString()); focusWeb(); break
        case "duplicatetab": duplicateTab(); break
        case "togglebookmark": toggleBookmark(); break
        case "showbookmarks": openBookmarks(); break
        case "desktopua":
            useDesktopUA = !useDesktopUA
            webView.reload()
            break
        case "zoomin": applyZoom(zoomLevel + 0.1); break
        case "zoomout": applyZoom(zoomLevel - 0.1); break
        }
    }

    WebEngineProfile {
        id: profil
        offTheRecord: false
        storageName: "horizon"
        persistentStoragePath: dossierWeb
        cachePath: dossierCache
        httpCacheType: WebEngineProfile.DiskHttpCache
        httpCacheMaximumSize: 209715200
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        spellCheckEnabled: false
        httpUserAgent: root.useDesktopUA
            ? "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/102.0.5005.177 Safari/537.36"
            : "Mozilla/5.0 (Linux; Ubuntu 24.04 like Android 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/102.0.5005.177 Mobile Safari/537.36"
    }

    // Tout ce qui n'est pas le clavier : se raccourcit quand le clavier est ouvert
    Item {
        id: page
        width: parent.width
        height: clavier.active ? clavier.y : parent.height
        clip: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                id: topBar
                visible: root.barShown && !root.videoPleinEcran
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                color: "#f7f7fa"

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: "#22000000"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 4

                    Icone { text: "⌂"; onAppui: goHome() }
                    Icone { text: "‹"; taille: 28; implicitWidth: 28; visible: webView.canGoBack; onAppui: webView.goBack() }
                    Icone { text: "›"; taille: 28; implicitWidth: 28; visible: webView.canGoForward; onAppui: webView.goForward() }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 34
                        radius: 17
                        color: "#e8e8ee"

                        MouseArea { anchors.fill: parent; onClicked: openAddress() }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 4
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: "#1c1c1e"
                                font.pixelSize: 13
                                text: webView.loading
                                      ? ("Chargement " + Math.round(webView.loadProgress) + " %")
                                      : (webView.url.toString() === "about:blank" ? "Nouvel onglet" : hostOf(webView.url.toString()))
                            }

                            Icone {
                                implicitWidth: 28
                                implicitHeight: 28
                                taille: 17
                                text: root.isBookmarked ? "★" : "☆"
                                color: root.isBookmarked ? "#ff9500" : "#8e8e93"
                                onAppui: toggleBookmark()
                            }
                        }
                    }

                    Icone { text: webView.loading ? "✕" : "↻"; onAppui: webView.loading ? webView.stop() : webView.reload() }
                    Icone { text: "↗"; onAppui: openShare() }
                    Icone { text: "⧉"; taille: 18; onAppui: openTabs() }
                    Icone { text: "⋯"; taille: 24; onAppui: openMenu() }
                }
            }

            WebEngineView {
                id: webView
                Layout.fillWidth: true
                Layout.fillHeight: true
                url: "about:blank"
                profile: profil
                backgroundColor: "#111111"

                settings.pluginsEnabled: false
                settings.showScrollBars: false
                settings.hyperlinkAuditingEnabled: false
                settings.javascriptCanOpenWindows: false
                settings.fullScreenSupportEnabled: true
                // Sinon la page reprend le focus pendant qu'on tape une adresse
                settings.focusOnNavigationEnabled: false

                onJavaScriptConsoleMessage: function(level, message, lineNumber, sourceID) {
                    if (level === WebEngineView.ErrorMessageLevel)
                        console.log("[JS] " + message + " @ " + String(sourceID).slice(0, 80))
                }
                onTitleChanged: {
                    if (currentTab >= 0 && currentTab < tabModel.count)
                        tabModel.setProperty(currentTab, "title", title.length > 0 ? title : hostOf(url.toString()))
                }
                onUrlChanged: {
                    if (currentTab >= 0 && currentTab < tabModel.count)
                        tabModel.setProperty(currentTab, "url", url.toString())
                    updateBookmarkState()
                }
                onNewWindowRequested: function(request) {
                    var u = request.requestedUrl.toString()
                    if (u === "" || u === "about:blank") return
                    tabModel.append({ url: u, title: hostOf(u) })
                    currentTab = tabModel.count - 1
                    webView.url = u
                }
                onFeaturePermissionRequested: function(securityOrigin, feature) {
                    // Micro accordé aux seuls sites Google (Gemini), comme auparavant
                    var audio = feature === WebEngineView.MediaAudioCapture || feature === WebEngineView.MediaAudioVideoCapture
                    var accord = audio && /(^|\.)google\.(com|fr)$/.test(hostOf(securityOrigin))
                    console.log("[horizon] permission " + feature + " " + securityOrigin + " : " + (accord ? "accordée" : "refusée"))
                    webView.grantFeaturePermission(securityOrigin, feature, accord)
                }
                onFullScreenRequested: function(request) {
                    root.videoPleinEcran = request.toggleOn
                    request.accept()
                }
                onLoadingChanged: function(info) {
                    if (info.status === WebEngineView.LoadSucceededStatus) {
                        webView.zoomFactor = root.zoomLevel
                        console.log("[horizon] page chargée : " + hostOf(webView.url.toString()))
                        focusWeb()
                    }
                }
                onRenderProcessTerminated: function(status, code) {
                    console.log("[horizon] le moteur de la page s'est arrêté, état " + status + " code " + code)
                }
            }
        }

        // Poignée pour afficher / masquer la barre du navigateur
        Rectangle {
            visible: !root.videoPleinEcran
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.barShown ? topBar.height : 0
            width: 64
            height: 22
            radius: 11
            color: "#99000000"
            Text { anchors.centerIn: parent; text: root.barShown ? "▲" : "▼"; color: "white"; font.pixelSize: 11 }
            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: root.barShown = !root.barShown }
        }

        Rectangle {
            id: tabsView
            property bool ouvert: false
            anchors.fill: parent
            color: "#0b0b0d"
            z: 150
            visible: ouvert || opacity > 0
            enabled: ouvert
            opacity: ouvert ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Onglets (" + tabModel.count + ")"
                        color: "white"
                        font.pixelSize: 20
                        font.bold: true
                        Layout.fillWidth: true
                    }
                    Icone { implicitWidth: 80; taille: 16; text: "Fermer"; onAppui: closeTabs() }
                }

                GridView {
                    id: tabsGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: Math.floor(width / 2)
                    cellHeight: Math.floor(cellWidth * 1.35)
                    model: tabModel

                    delegate: Item {
                        width: tabsGrid.cellWidth
                        height: tabsGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 14
                            color: index === currentTab ? "#2c2c2e" : "#1c1c1e"
                            border.color: index === currentTab ? "#0a84ff" : "#333336"
                            border.width: 1

                            MouseArea { anchors.fill: parent; onClicked: switchTab(index) }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: model.title.length ? model.title : hostOf(model.url)
                                        color: "white"
                                        elide: Text.ElideRight
                                        font.pixelSize: 13
                                        font.bold: true
                                        Layout.fillWidth: true
                                    }
                                    Icone { implicitWidth: 28; implicitHeight: 28; taille: 18; color: "#ff453a"; text: "×"; onAppui: closeTab(index) }
                                }
                                Text {
                                    text: hostOf(model.url)
                                    color: "#9a9aa0"
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Item { Layout.fillHeight: true }
                                Text { text: "Appuyer pour ouvrir"; color: "#6e6e73"; font.pixelSize: 11 }
                            }
                        }
                    }
                }

                Bouton {
                    text: "＋ Nouvel onglet"
                    Layout.fillWidth: true
                    onAppui: newTab()
                }
            }
        }

        Rectangle {
            id: actionsSheet
            property bool ouvert: false
            property var actions: []
            anchors.fill: parent
            z: 210
            color: "#88000000"
            visible: ouvert || opacity > 0
            enabled: ouvert
            opacity: ouvert ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent; onClicked: closeActions() }

            Rectangle {
                width: parent.width
                height: Math.min(actionsColumn.height + 24, parent.height)
                anchors.bottom: parent.bottom
                radius: 18
                color: "#1c1c1e"

                Flickable {
                    anchors.fill: parent
                    anchors.topMargin: 12
                    anchors.bottomMargin: 12
                    clip: true
                    contentHeight: actionsColumn.height

                    Column {
                        id: actionsColumn
                        width: parent.width

                        Repeater {
                            model: actionsSheet.actions
                            delegate: Rectangle {
                                width: actionsColumn.width
                                height: 50
                                color: "transparent"

                                Text {
                                    x: 20
                                    width: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.icon
                                    color: "#0a84ff"
                                    font.pixelSize: 17
                                }
                                Text {
                                    x: 56
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: "#0a84ff"
                                    font.pixelSize: 16
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    height: 1
                                    width: parent.width - 40
                                    color: "#2c2c2e"
                                }
                                MouseArea { anchors.fill: parent; onClicked: root.dispatchAction(modelData.id) }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: bookmarksSheet
            property bool ouvert: false
            anchors.fill: parent
            z: 215
            color: "#88000000"
            visible: ouvert || opacity > 0
            enabled: ouvert
            opacity: ouvert ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent; onClicked: closeBookmarks() }

            Rectangle {
                width: parent.width
                height: parent.height * 0.75
                anchors.bottom: parent.bottom
                radius: 18
                color: "#1c1c1e"
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Favoris"
                            color: "white"
                            font.pixelSize: 20
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        Icone { implicitWidth: 80; taille: 16; text: "Fermer"; onAppui: closeBookmarks() }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ListView {
                            id: bookmarksList
                            anchors.fill: parent
                            clip: true
                            model: bookmarksModel
                            spacing: 4

                            delegate: Rectangle {
                                width: bookmarksList.width
                                height: 56
                                color: "#2c2c2e"
                                radius: 10

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        webView.url = model.url
                                        closeBookmarks()
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 4
                                    spacing: 4

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            text: model.title
                                            color: "white"
                                            font.pixelSize: 14
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: hostOf(model.url)
                                            color: "#8e8e93"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Icone {
                                        taille: 18
                                        color: "#ff453a"
                                        text: "×"
                                        onAppui: {
                                            bookmarksModel.remove(index)
                                            saveBookmarks()
                                            updateBookmarkState()
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: bookmarksModel.count === 0
                            anchors.centerIn: parent
                            text: "Aucun favori"
                            color: "#6e6e73"
                            font.pixelSize: 15
                        }
                    }
                }
            }
        }

        Rectangle {
            id: addressSheet
            property bool ouvert: false
            anchors.fill: parent
            z: 220
            color: "#99000000"
            visible: ouvert || opacity > 0
            enabled: ouvert
            opacity: ouvert ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent; onClicked: closeAddress() }

            Rectangle {
                width: parent.width
                height: Math.min(200, parent.height)
                anchors.bottom: parent.bottom
                radius: 18
                color: "#1c1c1e"
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 12

                    TextField {
                        id: addrField
                        Layout.fillWidth: true
                        implicitHeight: 44
                        color: "white"
                        placeholderText: "Rechercher ou saisir une adresse"
                        placeholderTextColor: "#8e8e93"
                        font.pixelSize: 16
                        selectByMouse: true
                        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhPreferLowercase | Qt.ImhNoPredictiveText
                        EnterKeyAction.actionId: EnterKeyAction.Go
                        background: Rectangle { color: "#2c2c2e"; radius: 12 }
                        onAccepted: goFromAddress()
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Bouton { text: "Annuler"; Layout.fillWidth: true; onAppui: closeAddress() }
                        Bouton { text: "Aller"; principal: true; Layout.fillWidth: true; onAppui: goFromAddress() }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Bouton { text: "Recharger"; Layout.fillWidth: true; onAppui: { webView.reload(); closeAddress() } }
                        Bouton { text: "Copier le lien"; Layout.fillWidth: true; onAppui: { copyText(webView.url.toString()); closeAddress() } }
                    }
                }
            }
        }
    }

    // ---- Clavier ----

    InputPanel {
        id: clavier
        z: 500
        // Qt 6.4 calcule la largeur des touches Maj, &123 et Entrée avant que le clavier soit
        // placé et les coupe au bord : une retouche de largeur après l'ouverture les recalcule
        property int retouche: 1
        width: root.width - retouche
        y: active ? root.height - height : root.height
        opacity: emojis.visible ? 0 : 1
        enabled: !emojis.visible
        onActiveChanged: {
            if (active) {
                recalcul.start()
                montrerChamp.restart()
            } else {
                retouche = 1
                Panneau.emoji = false
            }
        }
        Timer { id: recalcul; interval: 200; onTriggered: clavier.retouche = 0 }
    }

    // Fait défiler la page pour que le champ saisi reste visible au-dessus du clavier
    Timer {
        id: montrerChamp
        interval: 400
        onTriggered: if (webView.activeFocus) webView.runJavaScript(
            "(function(){var e=document.activeElement;if(e&&(e.tagName==='INPUT'||e.tagName==='TEXTAREA'||e.isContentEditable))e.scrollIntoViewIfNeeded()})()")
    }

    // Grandes touches. À régler une fois le clavier créé : le faire pendant sa création plante
    function dimensionnerClavier() {
        if (!clavier.keyboard.style || root.width <= 0) return false
        clavier.keyboard.style.keyboardDesignWidth = root.height > root.width ? 1280 : 2560
        // Un appui sur le globe passe directement du français à l'anglais, sans petite liste
        clavier.keyboard.style.languagePopupListEnabled = false
        return true
    }
    Timer { id: reglageClavier; interval: 500; running: true; repeat: true; onTriggered: if (root.dimensionnerClavier()) stop() }
    onWidthChanged: reglageClavier.restart()

    Connections {
        target: InputContext
        function onLocaleChanged() {
            if (clavier.active && (InputContext.locale === "fr_FR" || InputContext.locale === "en_GB"))
                reglages.langue = InputContext.locale
        }
    }

    // ---- Panneau des emoji, à la place des touches ----

    Rectangle {
        id: emojis
        z: 510
        y: clavier.y
        width: root.width
        height: clavier.height
        visible: clavier.active && Panneau.emoji === true
        color: "#263238"
        property int categorie: 0
        readonly property var categories: [
            { nom: "😀", liste: "😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 😚 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🤫 🤔 🤐 🤨 😐 😑 😶 😏 😒 🙄 😬 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🥵 🥶 🥴 😵 🤯 🤠 🥳 😎 🤓 🧐 😕 😟 🙁 😮 😯 😲 😳 🥺 😦 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 💩 🤡 👻 👽 🤖" },
            { nom: "👍", liste: "👍 👎 👌 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ ✋ 🤚 🖐️ 🖖 👋 🤝 👏 🙌 👐 🤲 🙏 ✍️ 💪 👀 👅 👄 🧠 👶 🧒 👦 👧 🧑 👨 👩 🧓 👴 👵 🤷 🤦 💁 🙋 🙅 🙆" },
            { nom: "❤️", liste: "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 💋 💯 ✨ ⭐ 🌟 💥 🔥 🎉 🎊 🎁 🎂 ✅ ❌ ❓ ❗ ⚠️ 💤" },
            { nom: "🐶", liste: "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🐺 🐗 🐴 🦄 🐝 🐛 🦋 🐌 🐞 🐢 🐍 🐙 🐠 🐬 🐳 🌵 🎄 🌲 🌳 🌴 🌱 🌿 🍀 🌸 🌹 🌻 🌞 🌙 ⛅ 🌈 ❄️ ⚡ 🌊" },
            { nom: "🍎", liste: "🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🍆 🥔 🥕 🌽 🥦 🍄 🥜 🍞 🥐 🥖 🥨 🧀 🥚 🍳 🥞 🥓 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🌮 🥗 🍝 🍜 🍲 🍣 🍱 🍚 🍦 🍰 🧁 🍫 🍬 🍩 🍪 ☕ 🍵 🥤 🍺 🍻 🥂 🍷 🍸 🍹 🍾" },
            { nom: "⚽", liste: "⚽ 🏀 🏈 ⚾ 🎾 🏐 🎱 🏓 🏸 🥊 🎯 🎮 🎲 🎼 🎵 🎶 🎤 🎧 🎸 🎹 🥁 🚗 🚕 🚌 🏎️ 🚓 🚑 🚒 🚲 🛵 ✈️ 🚀 🚁 ⛵ 🚢 🚆 🏠 🏢 🏖️ ⛰️ 🗼 📱 💻 ⌚ 📷 🎥 📺 💡 🔦 📚 ✏️ 📎 📌 🔒 🔑 🔨 💰 💳 📧 📅 ⏰" }
        ]
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: emojis.categories
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 6
                        color: index === emojis.categorie ? "#4e5b62" : "transparent"
                        Text { anchors.centerIn: parent; text: modelData.nom; font.pixelSize: 20; font.family: "Noto Color Emoji" }
                        MouseArea { anchors.fill: parent; onClicked: { emojis.categorie = index; grille.positionViewAtBeginning() } }
                    }
                }
            }

            GridView {
                id: grille
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: Math.floor(width / 8)
                cellHeight: 42
                model: emojis.visible ? emojis.categories[emojis.categorie].liste.split(" ") : []
                delegate: Item {
                    width: grille.cellWidth
                    height: grille.cellHeight
                    Text { anchors.centerIn: parent; text: modelData; font.pixelSize: 26; font.family: "Noto Color Emoji"; color: "white" }
                    MouseArea { anchors.fill: parent; onClicked: InputContext.commit(modelData) }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Bouton { text: "ABC"; implicitWidth: 64; onAppui: Panneau.emoji = false }
                Bouton { text: "espace"; Layout.fillWidth: true; onAppui: InputContext.inputEngine.virtualKeyClick(Qt.Key_Space, " ", Qt.NoModifier) }
                Bouton { text: "⌫"; implicitWidth: 64; onAppui: InputContext.inputEngine.virtualKeyClick(Qt.Key_Backspace, "", Qt.NoModifier) }
                Bouton { text: "↵"; implicitWidth: 64; onAppui: InputContext.inputEngine.virtualKeyClick(Qt.Key_Return, "\n", Qt.NoModifier) }
            }
        }
    }

    // Sur le Pixel 3a, le plein écran demandé à l'ouverture peut s'arrêter avant le bas
    Timer {
        interval: 1000
        running: true
        onTriggered: {
            console.log("[horizon] fenêtre " + root.width + "x" + root.height + ", écran " + Screen.width + "x" + Screen.height)
            if (root.height < Screen.height - 5) { root.showNormal(); root.showFullScreen(); verification.start() }
        }
    }
    Timer {
        id: verification
        interval: 1000
        onTriggered: console.log("[horizon] après nouvel essai : fenêtre " + root.width + "x" + root.height)
    }

    Component.onCompleted: {
        // Correctifs JavaScript, à poser avant la première page
        profil.userScripts.collection = [{
            name: "polyfills",
            sourceUrl: Qt.resolvedUrl("polyfills.js"),
            injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.MainWorld,
            runsOnSubFrames: true
        }]
        VirtualKeyboardSettings.activeLocales = ["fr_FR", "en_GB"]
        VirtualKeyboardSettings.locale = reglages.langue
        zoomLevel = (reglages.zoom >= 0.5 && reglages.zoom <= 2.0) ? reglages.zoom : 0.9
        loadBookmarks()
        tabModel.append({ url: defaultHome, title: "Google" })
        currentTab = 0
        webView.zoomFactor = zoomLevel
        webView.url = defaultHome
    }
}
