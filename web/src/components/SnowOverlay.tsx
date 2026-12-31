import { useMemo } from "react";
import { useStore } from "../store";

/** New Year snow: December 25 – January 5 (inclusive). */
export function isSnowSeason(now: Date = new Date()): boolean {
    const month = now.getMonth() + 1;
    const day = now.getDate();
    return (month === 12 && day >= 25) || (month === 1 && day <= 5);
}

type Flake = {
    left: number;
    size: number;
    duration: number;
    delay: number;
    drift: number;
    opacity: number;
};

/** Decorative falling snow; never blocks clicks (pointer-events: none). */
export function SnowOverlay() {
    const snow = useStore((s) => s.personalization.snow);
    const active = snow && isSnowSeason();
    const flakes = useMemo<Flake[]>(() => {
        // Simple seeded generator so the snow looks the same between renders.
        let seed = 2512;
        const random = () => {
            seed = (seed * 1664525 + 1013904223) % 4294967296;
            return seed / 4294967296;
        };
        return Array.from({ length: 46 }, () => ({
            left: random() * 100,
            size: 3 + random() * 6,
            duration: 7 + random() * 9,
            delay: -random() * 16,
            drift: (random() - 0.5) * 120,
            opacity: 0.45 + random() * 0.45,
        }));
    }, []);
    if (!active) return null;
    return (
        <div className="snow-layer" aria-hidden="true">
            {flakes.map((flake, index) => (
                <span
                    key={index}
                    className="snow-flake"
                    style={
                        {
                            left: `${flake.left}%`,
                            width: flake.size,
                            height: flake.size,
                            opacity: flake.opacity,
                            animationDuration: `${flake.duration}s`,
                            animationDelay: `${flake.delay}s`,
                            "--snow-drift": `${flake.drift}px`,
                        } as React.CSSProperties
                    }
                />
            ))}
        </div>
    );
}
