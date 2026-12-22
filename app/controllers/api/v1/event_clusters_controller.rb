# frozen_string_literal: true

module Api
  module V1
    # Clusters by hand (Clustering::Actions, same as the web): merge, take an
    # event out, pick the primary, dismiss a suggestion. No AI, so not paid.
    class EventClustersController < BaseController
      def merge
        respond_with actions.merge(params[:event_ids]), code: "too_few"
      end

      def detach
        respond_with actions.detach(own_event.id), code: "not_clustered"
      end

      def set_primary
        respond_with actions.set_primary(own_event.id), code: "not_clustered"
      end

      def dismiss_suggestion
        similarity = EventSimilarity.where(user_id: current_user.id).find(params[:id])
        respond_with actions.dismiss_suggestion(similarity.id), code: "invalid"
      end

      private

      # 404 for another account's event, before anything is looked at.
      def own_event
        current_user.events.find(params[:id])
      end

      def actions
        Clustering::Actions.new(current_user)
      end

      def respond_with(result, code:)
        return render_alert(result.message, code: code) unless result.ok?

        render json: { notice: result.message, cluster: Serializers.event_cluster(result.cluster) }
      end
    end
  end
end
