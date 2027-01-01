#include <cstdio>

#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QThread>
#include <QWheelEvent>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    if (argc != 2) return 2;
    qmlRegisterModule("ymusic.ui", 1, 0);
    QQmlEngine engine;
    // Keep the generated application module beside the test binary out of this fixture.
    auto imports = engine.importPathList();
    imports.removeAll(QCoreApplication::applicationDirPath());
    engine.setImportPathList(imports);
    engine.rootContext()->setContextProperty("AppSettings", QVariantMap{{"scrollSpeed", 1.8}});
    engine.rootContext()->setContextProperty("Appearance", QVariantMap{{"performanceMode", false}});
    QQmlComponent component(&engine);
    component.setData(R"(
        import QtQuick
        Flickable {
            id: flick
            width: 400; height: 500; contentHeight: 4000
            FastWheel { id: wheel; target: flick }
            readonly property real destination: wheel.activeFlick ? wheel.targetY : contentY
        }
    )", QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1]) + "/Test.qml"));
    QQuickWindow window;
    window.resize(400, 500);
    QScopedPointer<QObject> view(component.create());
    if (!view) {
        std::fprintf(stderr, "%s\n", qPrintable(component.errorString()));
        return 2;
    }
    qobject_cast<QQuickItem *>(view.data())->setParentItem(window.contentItem());
    window.show();
    app.processEvents();

    auto send = [&](Qt::ScrollPhase phase, int pixels, int angle) {
        QWheelEvent event({100, 100}, {100, 100}, {0, -pixels}, {0, -angle},
                          Qt::NoButton, Qt::NoModifier, phase, false,
                          Qt::MouseEventSynthesizedBySystem);
        QCoreApplication::sendEvent(&window, &event);
    };
    auto step = [&](Qt::ScrollPhase phase, int pixels, int angle) {
        const double before = view->property("destination").toDouble();
        send(phase, pixels, angle);
        return view->property("destination").toDouble() - before;
    };

    send(Qt::ScrollBegin, 1, 8);
    const double fast = step(Qt::ScrollUpdate, 15, 120);
    const double tiny = step(Qt::ScrollUpdate, 0, 2);
    QThread::msleep(45);
    const double slow = step(Qt::ScrollUpdate, 15, 120);
    const double momentum = step(Qt::ScrollMomentum, 1, 0);
    send(Qt::ScrollEnd, 0, 0);
    const double notch = step(Qt::NoScrollPhase, 15, 120);
    std::fprintf(stderr, "fast=%g slow=%g tiny=%g momentum=%g notch=%g\n",
                 fast, slow, tiny, momentum, notch);
    return qFuzzyCompare(fast, 15.) && qFuzzyCompare(slow, fast)
        && tiny > 0 && tiny < 1 && qFuzzyCompare(momentum, 1.)
        && qFuzzyCompare(notch, 135.) ? 0 : 1;
}
