defmodule FarmbotOS.SequenceOnBoot do
  @moduledoc """
  Request an existing Sequence to be scheduled for execution at earliest opportunity.

  Process code which can be run by a "fire-and-forget" Supervised Task.

  Waits for the first sync with the server so that an updated boot
  sequence is used. The sequence is stored locally, so if the server
  can't be reached within `@max_wait_ms` it runs from the local copy.
  """

  @poll_ms 5_000
  @max_wait_ms 5 * 60_000

  def schedule_boot_sequence(
        max_wait_ms \\ @max_wait_ms,
        poll_ms \\ @poll_ms
      ) do
    await_fbos_synced(max_wait_ms, poll_ms)
  end

  # Polls instead of subscribing to BotState: a subscriber receives
  # every BotState change, and this task would have to drain them all.
  defp await_fbos_synced(remaining_ms, poll_ms) do
    sync_status = FarmbotOS.BotState.fetch().informational_settings.sync_status

    cond do
      sync_status == "synced" ->
        do_schedule_sequence()

      remaining_ms <= 0 ->
        FarmbotOS.Logger.info(
          2,
          "Not synced with the server yet. Continuing boot with locally stored data."
        )

        do_schedule_sequence()

      true ->
        Process.sleep(poll_ms)
        await_fbos_synced(remaining_ms - poll_ms, poll_ms)
    end
  end

  defp do_schedule_sequence do
    boot_sequence_id = FarmbotOS.Asset.fbos_config(:boot_sequence_id)

    if not is_nil(boot_sequence_id) do
      FarmbotOS.Logger.success(
        1,
        "FarmBot is booted. Executing boot sequence..."
      )

      case FarmbotOS.Celery.SysCallGlue.get_sequence(boot_sequence_id) do
        {:error, reason} ->
          FarmbotOS.Logger.error(1, "Can't run boot sequence: #{reason}")

        boot_sequence_ast ->
          now = DateTime.utc_now()

          Process.whereis(FarmbotOS.Celery.Scheduler)
          |> FarmbotOS.Celery.Scheduler.schedule(boot_sequence_ast, now, %{})
      end
    else
      FarmbotOS.Logger.success(1, "FarmBot is booted.")
    end
  end
end
