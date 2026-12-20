# frozen_string_literal: true

module DiscourseDirectory
  # Reads a public profile from Instagram's profile page. This is not a
  # supported API, so failures are sorted by what they say about the next
  # attempt: Blocked means Instagram is refusing this server, NotFound is
  # about one handle, Unreadable means the page no longer carries the data.
  class InstagramClient
    Profile = Data.define(:name, :bio, :image_url)

    class Error < StandardError
    end

    class Blocked < Error
    end

    class NotFound < Error
    end

    class Unreadable < Error
    end

    MAX_PROFILE_SIZE = 2.megabytes
    BLOCKED_STATUSES = [401, 403, 429].freeze
    LOGIN_PATHS = %w[/accounts/login /challenge].freeze

    def profile(handle)
      html = fetch_profile_html(handle)
      json_profile(html, handle) || meta_profile(html, handle) || unreadable!(html)
    end

    def download_image(profile, handle)
      return if profile.image_url.blank?

      tempfile =
        FileHelper.download(
          profile.image_url,
          max_file_size: SiteSetting.max_image_size_kb.kilobytes,
          tmp_file_name: "instagram-#{handle}",
          follow_redirect: true,
          extra_headers: {
            "User-Agent" => Discourse.user_agent,
          },
        )
      raise Error, "Instagram profile image could not be downloaded" if tempfile.nil?

      upload =
        UploadCreator.new(
          tempfile,
          "#{handle}.jpg",
          type: "discourse_directory",
          origin: profile.image_url,
        ).create_for(Discourse.system_user.id)
      if !upload.persisted?
        raise Error,
              "Instagram profile image could not be saved: #{upload.errors.full_messages.to_sentence}"
      end

      upload
    ensure
      tempfile&.close!
    end

    private

    def fetch_profile_html(handle)
      html = +""
      destination =
        FinalDestination.new(
          "https://www.instagram.com/#{handle}/",
          max_redirects: 5,
          headers: {
            "User-Agent" => Discourse.user_agent,
          },
        )
      # get calls this for every response, redirects included; it follows
      # those itself and passes a body and final URI only on success.
      destination.get do |response, chunk, uri|
        next if response.is_a?(Net::HTTPRedirection)
        check_response!(response, uri)

        html << chunk
        raise Error, "Instagram profile response was too large" if html.bytesize > MAX_PROFILE_SIZE
      end
      raise Error, "Instagram profile response was empty" if html.blank?

      html
    end

    def check_response!(response, uri)
      if response.is_a?(Net::HTTPSuccess)
        raise Error, "Instagram profile request failed" if uri.blank?
        if LOGIN_PATHS.any? { |path| uri.path.to_s.start_with?(path) }
          raise Blocked, "Instagram asked for a login"
        end
        return
      end

      status = response.code.to_i
      if BLOCKED_STATUSES.include?(status)
        raise Blocked, "Instagram refused the request (HTTP #{status})"
      end
      raise NotFound, "Instagram has no profile at this handle" if status == 404
      raise Error, "Instagram returned HTTP #{status}"
    end

    # The JSON Instagram embeds for its own app: name, biography and picture.
    def json_profile(html, handle)
      username = json_string(html, "username")
      return if username.blank?
      raise NotFound, "Instagram returned a different profile" if !username.casecmp?(handle)

      Profile.new(
        name: json_string(html, "full_name"),
        bio: json_string(html, "biography"),
        image_url: json_string(html, "profile_pic_url"),
      )
    end

    # Link-preview tags, for pages without the JSON. They carry the name and
    # picture but no biography; a nil bio keeps the last synced one.
    def meta_profile(html, handle)
      doc = Nokogiri.HTML5(html)
      url = meta(doc, "og:url")
      return if url.blank?

      page_handle = URI.parse(url).path.to_s.delete_prefix("/").delete_suffix("/")
      raise NotFound, "Instagram returned a different profile" if !page_handle.casecmp?(handle)

      title = meta(doc, "og:title").to_s
      Profile.new(
        name: title[/\A(.+?) \(@/, 1],
        bio: nil,
        image_url: meta(doc, "og:image").presence,
      )
    rescue URI::InvalidURIError
      nil
    end

    def unreadable!(html)
      raise Blocked, "Instagram asked for a login" if html.include?("/accounts/login")
      raise Unreadable, "Instagram's profile page did not include the profile"
    end

    def meta(doc, property)
      doc.at_css("meta[property='#{property}']")&.[]("content")
    end

    def json_string(html, key)
      match = html.match(/"#{Regexp.escape(key)}":"((?:\\.|[^"\\])*)"/)
      return if match.nil?

      JSON.parse(%("#{match[1]}"))
    end
  end
end
