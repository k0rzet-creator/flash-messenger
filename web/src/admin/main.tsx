import { createRoot } from "react-dom/client";
import "../styles/app.css";
import "../styles/admin.css";
import { AdminApp } from "./AdminApp";

const root = document.getElementById("root");
if (root) createRoot(root).render(<AdminApp />);
