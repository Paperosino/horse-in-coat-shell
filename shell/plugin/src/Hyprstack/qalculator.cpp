#include "qalculator.hpp"

#include <QCache>
#include <QRegularExpression>
#include <qstringlist.h>
#include <qtconcurrentrun.h>

#include <libqalculate/qalculate.h>

#include "util/i18n.hpp"

namespace hyprstack {

using Qt::StringLiterals::operator""_s;
using util::i18n::mark;

QMutex Qalculator::s_calculatorMutex;

Qalculator::Qalculator(QObject* parent)
    : QObject(parent) {
    if (!CALCULATOR) {
        // Calculator constructor sets the global `calculator` pointer (CALCULATOR macro),
        // but we need to assign it to a var so compiler doesn't flag it as a leak
        static const auto* s_instance = new Calculator();
        Q_UNUSED(s_instance)
        CALCULATOR->loadExchangeRates();
        CALCULATOR->loadGlobalDefinitions();
        CALCULATOR->loadLocalDefinitions();
    }
}

QString Qalculator::eval(const QString& expr, bool printExpr) {
    if (expr.isEmpty()) {
        return {};
    }

    const auto [formatted, raw] = evaluate(expr);
    return printExpr ? formatted : raw;
}

void Qalculator::evalAsync(const QString& expr) {
    const auto gen = ++m_generation;

    if (expr.isEmpty()) {
        clearResult();
        setBusy(false);
        return;
    }

    setBusy(true);

    QtConcurrent::run([expr] {
        return evaluate(expr);
    }).then(this, [this, gen](const QPair<QString, QString>& result) {
        applyResult(gen, result);
    });
}

QString Qalculator::result() const {
    return m_result;
}

QString Qalculator::rawResult() const {
    return m_rawResult;
}

bool Qalculator::busy() const {
    return m_busy;
}

QPair<QString, QString> Qalculator::evaluate(const QString& expr) {
    const QMutexLocker locker(&s_calculatorMutex);

    // Cache only pure arithmetic. Rates, variables and time-dependent functions
    // must be evaluated again. The calculator mutex also protects the LRU.
    using Answer = QPair<QString, QString>;
    static QCache<QString, Answer> cache(64);
    static const QRegularExpression arithmetic(u"^[0-9. +*/()^%-]+$"_s);
    const bool reusable = expr.size() <= 512 && arithmetic.match(expr).hasMatch();
    if (reusable) {
        if (const auto* hit = cache.object(expr))
            return *hit;
    }

    const EvaluationOptions eo;
    PrintOptions po;
    po.interval_display = INTERVAL_DISPLAY_SIGNIFICANT_DIGITS;

    std::string parsed;
    const std::string result = CALCULATOR->calculateAndPrint(
        CALCULATOR->unlocalizeExpression(expr.toStdString(), eo.parse_options), 100, eo, po, &parsed);

    QStringList messages;
    bool hasError = false;
    while (CALCULATOR->message()) {
        const auto* msg = CALCULATOR->message();
        if (!msg->message().empty()) {
            hasError = hasError || msg->type() == MESSAGE_ERROR || msg->category() == MESSAGE_CATEGORY_PARSING;
            messages << QString::fromStdString(msg->message());
        }
        CALCULATOR->nextMessage();
    }

    if (!messages.isEmpty()) {
        const auto joined = messages.join(u"; "_s);
        if (hasError || result.empty())
            return {mark(u"error: %1"_s, {joined}), {}};

        // Keep the numerical answer when the local exchange rates are old.
        // Show the advisory alongside it but never copy it to the clipboard.
        const auto value = QString::fromStdString(result);
        return {mark(u"%1 — warning: %2"_s, {value, joined}), value};
    }

    Answer answer{u"%1 = %2"_s.arg(parsed).arg(result), QString::fromStdString(result)};
    if (reusable && !answer.second.isEmpty() && answer.first.size() <= 2048)
        cache.insert(expr, new Answer(answer));
    return answer;
}

void Qalculator::applyResult(quint64 gen, const QPair<QString, QString>& result) {
    if (gen != m_generation)
        return;

    const auto& [formatted, raw] = result;

    if (m_result != formatted) {
        m_result = formatted;
        emit resultChanged();
    }
    if (m_rawResult != raw) {
        m_rawResult = raw;
        emit rawResultChanged();
    }

    setBusy(false);
}

void Qalculator::clearResult() {
    if (!m_result.isEmpty()) {
        m_result.clear();
        emit resultChanged();
    }
    if (!m_rawResult.isEmpty()) {
        m_rawResult.clear();
        emit rawResultChanged();
    }
}

void Qalculator::setBusy(bool busy) {
    if (m_busy == busy)
        return;

    m_busy = busy;
    emit busyChanged();
}

} // namespace hyprstack
