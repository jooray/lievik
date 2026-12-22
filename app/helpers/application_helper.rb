module ApplicationHelper
  # The `js.*` subtree for the current locale, English-backfilled so a key
  # missing from sk/cs/es still shows English rather than the raw key.
  # to_json escapes <, > and & as \u003c etc., so this is safe inside <script>.
  def js_translations
    english = I18n.t("js", locale: :en, default: {})
    return english if I18n.locale == :en

    english.deep_merge(I18n.t("js", default: {}))
  end

  # Language names in their own language, for switchers.
  LOCALE_NAMES = { en: "English", sk: "Slovenčina", cs: "Čeština", es: "Español" }.freeze

  # Where the native Android app is published (landing page and /user/edit).
  # Order is the order shown: Zapstore, Obtainium, then the plain APK.
  ANDROID_APP_LINKS = {
    zapstore: "https://zapstore.dev/apps/today.cypherpunk.lievik",
    obtainium: "obtainium://add/https://github.com/jooray/lievik",
    github: "https://github.com/jooray/lievik/releases/latest"
  }.freeze

  # True for an Android browser: the native app is then the first recommendation
  # (landing #install, /user/edit). Marks the response as varying by User-Agent so
  # no cache in between hands the Android variant to an iPhone or the reverse.
  def android_device?
    return @android_device if defined?(@android_device)

    vary = response.headers["Vary"].to_s.split(/\s*,\s*/)
    response.headers["Vary"] = (vary | [ "User-Agent" ]).join(", ")
    @android_device = request.user_agent.to_s.match?(/Android/i)
  end

  def locale_options
    I18n.available_locales.map { |l| [ LOCALE_NAMES.fetch(l, l.to_s), l.to_s ] }
  end

  MARKDOWN_RENDERER = Redcarpet::Markdown.new(
    Redcarpet::Render::HTML.new(
      filter_html: true,
      hard_wrap: true,
      link_attributes: { rel: "noopener noreferrer", target: "_blank" }
    ),
    autolink: true,
    fenced_code_blocks: true,
    no_intra_emphasis: true,
    strikethrough: true,
    tables: true,
    underline: true
  )

  # ONE absolute date/time format for the whole app. Views used to carry five
  # different strftime strings; always go through this instead. The pattern
  # itself is per-locale: `time.formats.app_datetime` in config/locales/helpers/.
  APP_DATETIME_FORMAT = :app_datetime

  # Accepts a Time/DateTime/Date, or a string (e.g. a timestamp read back out of
  # a JSON column). Returns "" rather than blowing up on nil or garbage.
  def format_datetime(value)
    return "" if value.blank?

    time = case value
    when String then (Time.zone.parse(value) rescue nil)
    when Date then value.to_time
    else value
    end
    return "" if time.blank?

    l(time, format: APP_DATETIME_FORMAT)
  end

  # "3 hours ago" in the current locale. Never concatenate "ago" by hand:
  # Slovak/Czech/Spanish put the preposition first and inflect the noun.
  def time_ago(time)
    return "" if time.blank?

    t("app.time_ago", time: time_ago_in_words(time))
  end

  # Event#event_type is a code value (original/reply/repost); this is its label.
  def event_type_label(event_type)
    t("app.event_types.#{event_type}", default: event_type.to_s.humanize)
  end

  # Link target for the language switcher: the page being viewed, with
  # ?locale= set (switch_locale remembers it). Pages rendered from a POST
  # (e.g. a failed form) have no GET twin, so they fall back to the dashboard.
  def locale_switch_path(code)
    return dashboard_path(locale: code) unless request.get? || request.head?

    "#{request.path}?#{request.query_parameters.merge("locale" => code.to_s).to_query}"
  end

  # A source's display name is optional (and the auto-created "manual" source
  # has none), so never interpolate `source.name` straight into a view — that
  # renders a dangling "from ".
  def source_label(source)
    source.nil? ? t("app.source_label.unknown") : source.display_label
  end

  # "+2 about the same item" on an event row outside a channel: links to the
  # cluster panel on the event's page. Callers preload :event_cluster.
  def cluster_chip(event)
    cluster = event.event_cluster
    return unless cluster && cluster.events_count > 1

    link_to t("event_clusters.members.more", count: cluster.events_count - 1), event_path(event, anchor: "cluster"),
            class: "inline-flex items-center px-1.5 py-0.5 rounded text-xs font-medium bg-purple-100 text-purple-900 dark:bg-purple-900/70 dark:text-purple-100 hover:underline"
  end

  def relevance_score_class(score)
    case score
    # Fit, not alarm: strong fits take the route blue, the middle stays warm
    # neutral, weak fits recede. Sent/unsent is carried elsewhere (sage/ochre).
    when 80..100 then "bg-purple-100 text-purple-900 dark:bg-purple-900/70 dark:text-purple-100"
    when 50..79 then "bg-gray-200 text-gray-800 dark:bg-gray-700 dark:text-gray-100"
    else "bg-gray-100 text-gray-500 dark:bg-gray-800 dark:text-gray-400"
    end
  end

  def top_relevant_channels(event, limit: 3)
    event.top_channel_events(limit: limit)
  end

  # Feed/relay-supplied URLs must never reach an href unfiltered — a
  # `javascript:` link would execute in-app when clicked. Returns nil if unsafe.
  def safe_external_url(url)
    return nil if url.blank?

    uri = URI.parse(url.to_s.strip)
    return nil unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
    return nil if uri.host.blank?

    uri.to_s
  rescue URI::InvalidURIError
    nil
  end

  # Host of an external URL, for labelling a link with the client it opens in
  # ("yakihonne.com", "primal.net", ...). The link template is user-supplied, so
  # it may not parse — fall back to a generic label at the call site.
  def external_host(url)
    safe = safe_external_url(url)
    return nil if safe.blank?

    URI.parse(safe).host&.sub(/\Awww\./, "")
  rescue URI::InvalidURIError
    nil
  end

  def render_markdown(content)
    return "" if content.blank?

    sanitize(
      MARKDOWN_RENDERER.render(content),
      tags: %w[p br h1 h2 h3 h4 h5 h6 ul ol li strong em a blockquote code pre hr],
      attributes: %w[href rel target]
    )
  end

  # The markdown editor is its own JS bundle, pulled in only by the ~4 pages
  # that have one (via content_for :head) instead of riding along in
  # application.js. Exactly one implementation is ever sent to the browser —
  # see User#markdown_editor and app/javascript/editor_*.js.
  def markdown_editor_tags
    editor = current_user&.markdown_editor || "overtype"

    tags = []
    # OverType generates its own CSS at runtime; only EasyMDE needs a stylesheet.
    tags << stylesheet_link_tag("easymde", "data-turbo-track": "reload") if editor == "easymde"
    tags << javascript_include_tag("editor_#{editor}", "data-turbo-track": "reload", type: "module")

    safe_join(tags, "\n")
  end
end
