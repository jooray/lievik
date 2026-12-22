# frozen_string_literal: true

# Editing clusters by hand: merge, take one event out, pick the primary,
# dismiss a "same project" suggestion. All of it is Clustering::Actions, shared
# with the app API; nothing here costs AI calls, so none of it is paywalled.
class EventClustersController < ApplicationController
  def merge
    respond_with_result actions.merge(params[:event_ids])
  end

  def detach
    respond_with_result actions.detach(own_event.id)
  end

  def set_primary
    respond_with_result actions.set_primary(own_event.id)
  end

  def dismiss_suggestion
    similarity = EventSimilarity.where(user_id: current_user.id).find(params[:id])
    respond_with_result actions.dismiss_suggestion(similarity.id)
  end

  private

  # 404 for another account's event, before anything is looked at.
  def own_event
    current_user.events.find(params[:id])
  end

  def actions
    Clustering::Actions.new(current_user)
  end

  def respond_with_result(result)
    redirect_back_or_to events_path, (result.ok? ? :notice : :alert) => result.message
  end
end
