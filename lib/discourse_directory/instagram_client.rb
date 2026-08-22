# frozen_string_literal: true

module DiscourseDirectory
  class InstagramClient
    Profile = Data.define(:name, :bio, :image_url)

    USER_AGENT = "Googlebot/2.1 (+http://www.google.com/bot.html)"
    MAX_PROFILE_SIZE = 2.megabytes

    def profile(handle)
      html = fetch_profile_html(handle)
      username = json_string(html, "username")
      if username.blank? || !username.casecmp?(handle)
        raise "Instagram did not return the requested public profile"
      end

      Profile.new(
        name: json_string(html, "full_name"),
        bio: json_string(html, "biography"),
        image_url: json_string(html, "profile_pic_url")
      )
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
            "User-Agent" => USER_AGENT
          }
        )
      raise "Instagram profile image could not be downloaded" if tempfile.nil?

      upload =
        UploadCreator.new(
          tempfile,
          "#{handle}.jpg",
          type: "discourse_directory",
          origin: profile.image_url
        ).create_for(Discourse.system_user.id)
      if !upload.persisted?
        raise "Instagram profile image could not be saved: #{upload.errors.full_messages.to_sentence}"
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
            "User-Agent" => USER_AGENT
          }
        )
      destination.get do |response, chunk, uri|
        if uri.blank? || !response.is_a?(Net::HTTPSuccess)
          raise "Instagram profile request failed"
        end

        html << chunk
        if html.bytesize > MAX_PROFILE_SIZE
          raise "Instagram profile response was too large"
        end
      end
      raise "Instagram profile response was empty" if html.blank?

      html
    end

    def json_string(html, key)
      match = html.match(/"#{Regexp.escape(key)}":"((?:\\.|[^"\\])*)"/)
      return if match.nil?

      JSON.parse(%("#{match[1]}"))
    end
  end
end
