import type { CSSProperties, ReactNode } from "react";
import { nameStyleGradient } from "../lib/nameStyles";

export function UserName({
    name,
    styleId,
    className,
    style,
}: {
    name: ReactNode;
    styleId?: string | null;
    className?: string;
    style?: CSSProperties;
}) {
    const gradient = nameStyleGradient(styleId);
    if (!gradient) {
        return (
            <span className={className} style={style}>
                {name}
            </span>
        );
    }
    return (
        <span
            className={`name-styled${className ? " " + className : ""}`}
            style={{
                ...style,
                backgroundImage: gradient,
                WebkitBackgroundClip: "text",
                backgroundClip: "text",
                color: "transparent",
            }}
        >
            {name}
        </span>
    );
}
