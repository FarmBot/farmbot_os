defmodule FarmbotOS.SequenceOnBootTest do
  alias FarmbotOS.SequenceOnBoot

  use ExUnit.Case
  use Mimic

  require Helpers

  defp sync_status(status) do
    %{informational_settings: %{sync_status: status}}
  end

  test "schedule_boot_sequence: synced" do
    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> 1 end)

    expect(FarmbotOS.BotState, :fetch, 1, fn -> sync_status("synced") end)

    sequence_ast = %{meta: %{sequence_name: "My Sequence"}}

    expect(FarmbotOS.Celery.SysCallGlue, :get_sequence, 1, fn _id ->
      sequence_ast
    end)

    expect(FarmbotOS.Celery.Scheduler, :schedule, 1, fn _pid, ast, _now, _ ->
      assert ast == sequence_ast
    end)

    Helpers.expect_log("FarmBot is booted. Executing boot sequence...")

    SequenceOnBoot.schedule_boot_sequence()
  end

  test "schedule_boot_sequence: no boot sequence" do
    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> nil end)

    expect(FarmbotOS.BotState, :fetch, 1, fn -> sync_status("synced") end)

    reject(FarmbotOS.Celery.SysCallGlue, :get_sequence, 1)
    reject(FarmbotOS.Celery.Scheduler, :schedule, 3)

    Helpers.expect_log("FarmBot is booted.")

    SequenceOnBoot.schedule_boot_sequence()
  end

  test "schedule_boot_sequence: boot sequence missing locally" do
    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> 1 end)

    expect(FarmbotOS.BotState, :fetch, 1, fn -> sync_status("synced") end)

    expect(FarmbotOS.Celery.SysCallGlue, :get_sequence, 1, fn _id ->
      {:error, "sequence not found"}
    end)

    reject(FarmbotOS.Celery.Scheduler, :schedule, 4)

    Helpers.expect_logs([
      "FarmBot is booted. Executing boot sequence...",
      "Can't run boot sequence: sequence not found"
    ])

    SequenceOnBoot.schedule_boot_sequence()
  end

  test "schedule_boot_sequence: waits until synced" do
    expect(FarmbotOS.BotState, :fetch, 3, fn ->
      case Process.get(:polls, 0) do
        n when n < 2 ->
          Process.put(:polls, n + 1)
          sync_status("syncing")

        _ ->
          sync_status("synced")
      end
    end)

    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> nil end)
    Helpers.expect_log("FarmBot is booted.")

    SequenceOnBoot.schedule_boot_sequence(1_000, 1)
  end

  test "schedule_boot_sequence: runs from local data when never synced" do
    # 10 ms budget polled every 5 ms: checks at 10, 5 and 0 ms left.
    expect(FarmbotOS.BotState, :fetch, 3, fn -> sync_status("sync_now") end)

    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> 1 end)

    sequence_ast = %{meta: %{sequence_name: "My Sequence"}}

    expect(FarmbotOS.Celery.SysCallGlue, :get_sequence, 1, fn _id ->
      sequence_ast
    end)

    expect(FarmbotOS.Celery.Scheduler, :schedule, 1, fn _pid, ast, _now, _ ->
      assert ast == sequence_ast
    end)

    Helpers.expect_logs([
      "Not synced with the server yet. Continuing boot with locally stored data.",
      "FarmBot is booted. Executing boot sequence..."
    ])

    SequenceOnBoot.schedule_boot_sequence(10, 5)
  end

  test "schedule_boot_sequence: does not subscribe to BotState" do
    reject(FarmbotOS.BotState, :subscribe, 0)
    expect(FarmbotOS.BotState, :fetch, 1, fn -> sync_status("synced") end)
    expect(FarmbotOS.Asset, :fbos_config, 1, fn _id -> nil end)
    Helpers.expect_log("FarmBot is booted.")

    SequenceOnBoot.schedule_boot_sequence()
  end
end
