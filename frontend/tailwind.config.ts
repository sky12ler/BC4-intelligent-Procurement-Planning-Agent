import type { Config } from "tailwindcss";

const config: Config = {
  content: [
    "./app/**/*.{js,ts,jsx,tsx,mdx}",
    "./components/**/*.{js,ts,jsx,tsx,mdx}",
    "./lib/**/*.{js,ts,jsx,tsx,mdx}"
  ],
  theme: {
    extend: {
      colors: {
        chrome: {
          50: "#f2f7f7",
          100: "#d8e8e6",
          200: "#b4d3cf",
          300: "#87b7b2",
          400: "#5f9b97",
          500: "#427f7d",
          600: "#346665",
          700: "#2a5050",
          800: "#243f40",
          900: "#1f3535"
        },
        ember: {
          400: "#eb7e52",
          500: "#d86538"
        }
      },
      boxShadow: {
        panel: "0 20px 60px rgba(15, 23, 42, 0.12)"
      }
    }
  },
  plugins: []
};

export default config;
