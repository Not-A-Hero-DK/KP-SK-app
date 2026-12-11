# Exercise release destinations without credentials or network access.
module UI
  def self.user_error!(message)
    raise ArgumentError, message
  end
end

def default_platform(_name)
end

def platform(name, &body)
  @current_platform = name
  body.call
end

def lane(name, &body)
  @publish ||= {}
  @publish[@current_platform] = body if name == :publish
end

def upload_to_play_store(**options)
  @upload = options
end

load File.expand_path("../../fastlane/Fastfile", __dir__)

ENV.update(
  "RELEASE_BUILD" => "2100000000",
  "PLAY_PACKAGE_NAME" => "example.release.test",
  "PLAY_SERVICE_ACCOUNT_JSON" => "{}",
  "RELEASE_AAB" => "unused.aab",
  "RELEASE_CHANNEL" => "production"
)

{
  nil => ["completed", false],
  "" => ["completed", false],
  "true" => ["completed", false],
  "false" => ["draft", true]
}.each do |review_setting, expected|
  ENV["PLAY_PRODUCTION_SUBMIT_FOR_REVIEW"] = review_setting
  @upload = nil
  @publish.fetch(:android).call
  actual = @upload.values_at(:track, :release_status, :changes_not_sent_for_review)
  raise "Incorrect Play settings for #{review_setting.inspect}: #{actual.inspect}" unless actual == ["production", *expected]
  raise "Must not silently skip review on upload error" if @upload[:rescue_changes_not_sent_for_review]
end

ENV["PLAY_PRODUCTION_SUBMIT_FOR_REVIEW"] = "treu"
@upload = nil
begin
  @publish.fetch(:android).call
  raise "Invalid Play review setting accepted"
rescue ArgumentError => error
  raise unless error.message.include?("PLAY_PRODUCTION_SUBMIT_FOR_REVIEW") && @upload.nil?
end

[:android, :ios].each do |store|
  ["beta", "build-only"].each do |channel|
    ENV["RELEASE_CHANNEL"] = channel
    @upload = nil
    begin
      @publish.fetch(store).call
      raise "Unexpected #{store} store access for #{channel}"
    rescue ArgumentError => error
      raise unless error.message.include?("production-only") && @upload.nil?
    end
  end
end

puts "Store release routing: all 9 scenarios passed"
