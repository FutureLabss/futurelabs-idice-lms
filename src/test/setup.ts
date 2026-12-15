import "@testing-library/jest-dom";

Object.defineProperty(window, "matchMedia", {
  writable: true,
  value: (query: string) => ({
    matches: false,
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => {},
  }),
});

// Components run inside the test hub (src/test/hubFixture.ts) instead of a live HubProvider.
import { vi, beforeEach } from "vitest";
import { setActiveFormat } from "@/lib/hubFormat";
import { setTestHubRoles, testHubSettings, testHubValue } from "./hubFixture";

vi.mock("@/hubs/HubProvider", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/hubs/HubProvider")>();
  return {
    ...actual,
    useHub: () => testHubValue(),
    useOptionalHub: () => testHubValue(),
    useHubSettings: () => testHubSettings,
  };
});

setActiveFormat(testHubSettings);
beforeEach(() => setTestHubRoles("admin"));
