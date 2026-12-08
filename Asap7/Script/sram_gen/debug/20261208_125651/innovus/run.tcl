setMultiCpuUsage -localCpu 8 -cpuPerRemoteHost 1 -remoteHost 0 -keepLicense true
setDistributeHost -local

source Default.globals
set init_design_uniquify 1
init_design

set_dont_touch [get_cells -hier *] true

setDesignMode -topRoutingLayer M5

floorPlan -site asap7sc7p5t -s 30.780 19.980 0.0 0.0 0.0 0.0

clearGlobalNets
globalNetConnect VDD -type pgpin -pin VDD -inst * -module {}
globalNetConnect VSS -type pgpin -pin VSS -inst * -module {}

addWellTap -cell TAPCELL_ASAP7_75t_R -cellInterval 30.780

createPhysicalPin clk -layer 5 -rect 14.706 9.840 14.730 10.140
createPhysicalPin ce_n -layer 5 -rect 14.802 9.840 14.826 10.140
createPhysicalPin we_n -layer 5 -rect 14.898 9.840 14.922 10.140
createPhysicalPin oe_n -layer 5 -rect 14.994 9.840 15.018 10.140
createPhysicalPin sdel[3] -layer 5 -rect 15.090 9.840 15.114 10.140
createPhysicalPin sdel[2] -layer 5 -rect 15.186 9.840 15.210 10.140
createPhysicalPin sdel[1] -layer 5 -rect 15.282 9.840 15.306 10.140
createPhysicalPin sdel[0] -layer 5 -rect 15.378 9.840 15.402 10.140
createPhysicalPin A[0] -layer 5 -rect 15.474 9.840 15.498 10.140
createPhysicalPin A[1] -layer 5 -rect 15.570 9.840 15.594 10.140
createPhysicalPin A[2] -layer 5 -rect 15.666 9.840 15.690 10.140
createPhysicalPin A[3] -layer 5 -rect 15.762 9.840 15.786 10.140
createPhysicalPin A[4] -layer 5 -rect 15.858 9.840 15.882 10.140
createPhysicalPin A[5] -layer 5 -rect 15.954 9.840 15.978 10.140
createPhysicalPin A[6] -layer 5 -rect 16.050 9.840 16.074 10.140
createPhysicalPin A[7] -layer 5 -rect 16.146 9.840 16.170 10.140
createPhysicalPin A[8] -layer 5 -rect 16.242 9.840 16.266 10.140
createPhysicalPin A[9] -layer 5 -rect 16.338 9.840 16.362 10.140
# WLT (Word Line Top) pins
createPhysicalPin wlt[0] -allowOutsideBoundary -layer 3 -rect 0.207 -0.150 0.225 20.130
createPhysicalPin wlt[1] -allowOutsideBoundary -layer 3 -rect 0.315 -0.150 0.333 20.130
createPhysicalPin wlt[2] -allowOutsideBoundary -layer 3 -rect 0.423 -0.150 0.441 20.130
createPhysicalPin wlt[3] -allowOutsideBoundary -layer 3 -rect 0.531 -0.150 0.549 20.130
createPhysicalPin wlt[4] -allowOutsideBoundary -layer 3 -rect 0.639 -0.150 0.657 20.130
createPhysicalPin wlt[5] -allowOutsideBoundary -layer 3 -rect 0.747 -0.150 0.765 20.130
createPhysicalPin wlt[6] -allowOutsideBoundary -layer 3 -rect 0.855 -0.150 0.873 20.130
createPhysicalPin wlt[7] -allowOutsideBoundary -layer 3 -rect 0.963 -0.150 0.981 20.130
createPhysicalPin wlt[8] -allowOutsideBoundary -layer 3 -rect 1.071 -0.150 1.089 20.130
createPhysicalPin wlt[9] -allowOutsideBoundary -layer 3 -rect 1.179 -0.150 1.197 20.130
createPhysicalPin wlt[10] -allowOutsideBoundary -layer 3 -rect 1.287 -0.150 1.305 20.130
createPhysicalPin wlt[11] -allowOutsideBoundary -layer 3 -rect 1.395 -0.150 1.413 20.130
createPhysicalPin wlt[12] -allowOutsideBoundary -layer 3 -rect 1.503 -0.150 1.521 20.130
createPhysicalPin wlt[13] -allowOutsideBoundary -layer 3 -rect 1.611 -0.150 1.629 20.130
createPhysicalPin wlt[14] -allowOutsideBoundary -layer 3 -rect 1.719 -0.150 1.737 20.130
createPhysicalPin wlt[15] -allowOutsideBoundary -layer 3 -rect 1.827 -0.150 1.845 20.130
createPhysicalPin wlt[16] -allowOutsideBoundary -layer 3 -rect 1.935 -0.150 1.953 20.130
createPhysicalPin wlt[17] -allowOutsideBoundary -layer 3 -rect 2.043 -0.150 2.061 20.130
createPhysicalPin wlt[18] -allowOutsideBoundary -layer 3 -rect 2.151 -0.150 2.169 20.130
createPhysicalPin wlt[19] -allowOutsideBoundary -layer 3 -rect 2.259 -0.150 2.277 20.130
createPhysicalPin wlt[20] -allowOutsideBoundary -layer 3 -rect 2.367 -0.150 2.385 20.130
createPhysicalPin wlt[21] -allowOutsideBoundary -layer 3 -rect 2.475 -0.150 2.493 20.130
createPhysicalPin wlt[22] -allowOutsideBoundary -layer 3 -rect 2.583 -0.150 2.601 20.130
createPhysicalPin wlt[23] -allowOutsideBoundary -layer 3 -rect 2.691 -0.150 2.709 20.130
createPhysicalPin wlt[24] -allowOutsideBoundary -layer 3 -rect 2.799 -0.150 2.817 20.130
createPhysicalPin wlt[25] -allowOutsideBoundary -layer 3 -rect 2.907 -0.150 2.925 20.130
createPhysicalPin wlt[26] -allowOutsideBoundary -layer 3 -rect 3.015 -0.150 3.033 20.130
createPhysicalPin wlt[27] -allowOutsideBoundary -layer 3 -rect 3.123 -0.150 3.141 20.130
createPhysicalPin wlt[28] -allowOutsideBoundary -layer 3 -rect 3.231 -0.150 3.249 20.130
createPhysicalPin wlt[29] -allowOutsideBoundary -layer 3 -rect 3.339 -0.150 3.357 20.130
createPhysicalPin wlt[30] -allowOutsideBoundary -layer 3 -rect 3.447 -0.150 3.465 20.130
createPhysicalPin wlt[31] -allowOutsideBoundary -layer 3 -rect 3.555 -0.150 3.573 20.130
createPhysicalPin wlt[32] -allowOutsideBoundary -layer 3 -rect 3.663 -0.150 3.681 20.130
createPhysicalPin wlt[33] -allowOutsideBoundary -layer 3 -rect 3.771 -0.150 3.789 20.130
createPhysicalPin wlt[34] -allowOutsideBoundary -layer 3 -rect 3.879 -0.150 3.897 20.130
createPhysicalPin wlt[35] -allowOutsideBoundary -layer 3 -rect 3.987 -0.150 4.005 20.130
createPhysicalPin wlt[36] -allowOutsideBoundary -layer 3 -rect 4.095 -0.150 4.113 20.130
createPhysicalPin wlt[37] -allowOutsideBoundary -layer 3 -rect 4.203 -0.150 4.221 20.130
createPhysicalPin wlt[38] -allowOutsideBoundary -layer 3 -rect 4.311 -0.150 4.329 20.130
createPhysicalPin wlt[39] -allowOutsideBoundary -layer 3 -rect 4.419 -0.150 4.437 20.130
createPhysicalPin wlt[40] -allowOutsideBoundary -layer 3 -rect 4.527 -0.150 4.545 20.130
createPhysicalPin wlt[41] -allowOutsideBoundary -layer 3 -rect 4.635 -0.150 4.653 20.130
createPhysicalPin wlt[42] -allowOutsideBoundary -layer 3 -rect 4.743 -0.150 4.761 20.130
createPhysicalPin wlt[43] -allowOutsideBoundary -layer 3 -rect 4.851 -0.150 4.869 20.130
createPhysicalPin wlt[44] -allowOutsideBoundary -layer 3 -rect 4.959 -0.150 4.977 20.130
createPhysicalPin wlt[45] -allowOutsideBoundary -layer 3 -rect 5.067 -0.150 5.085 20.130
createPhysicalPin wlt[46] -allowOutsideBoundary -layer 3 -rect 5.175 -0.150 5.193 20.130
createPhysicalPin wlt[47] -allowOutsideBoundary -layer 3 -rect 5.283 -0.150 5.301 20.130
createPhysicalPin wlt[48] -allowOutsideBoundary -layer 3 -rect 5.391 -0.150 5.409 20.130
createPhysicalPin wlt[49] -allowOutsideBoundary -layer 3 -rect 5.499 -0.150 5.517 20.130
createPhysicalPin wlt[50] -allowOutsideBoundary -layer 3 -rect 5.607 -0.150 5.625 20.130
createPhysicalPin wlt[51] -allowOutsideBoundary -layer 3 -rect 5.715 -0.150 5.733 20.130
createPhysicalPin wlt[52] -allowOutsideBoundary -layer 3 -rect 5.823 -0.150 5.841 20.130
createPhysicalPin wlt[53] -allowOutsideBoundary -layer 3 -rect 5.931 -0.150 5.949 20.130
createPhysicalPin wlt[54] -allowOutsideBoundary -layer 3 -rect 6.039 -0.150 6.057 20.130
createPhysicalPin wlt[55] -allowOutsideBoundary -layer 3 -rect 6.147 -0.150 6.165 20.130
createPhysicalPin wlt[56] -allowOutsideBoundary -layer 3 -rect 6.255 -0.150 6.273 20.130
createPhysicalPin wlt[57] -allowOutsideBoundary -layer 3 -rect 6.363 -0.150 6.381 20.130
createPhysicalPin wlt[58] -allowOutsideBoundary -layer 3 -rect 6.471 -0.150 6.489 20.130
createPhysicalPin wlt[59] -allowOutsideBoundary -layer 3 -rect 6.579 -0.150 6.597 20.130
createPhysicalPin wlt[60] -allowOutsideBoundary -layer 3 -rect 6.687 -0.150 6.705 20.130
createPhysicalPin wlt[61] -allowOutsideBoundary -layer 3 -rect 6.795 -0.150 6.813 20.130
createPhysicalPin wlt[62] -allowOutsideBoundary -layer 3 -rect 6.903 -0.150 6.921 20.130
createPhysicalPin wlt[63] -allowOutsideBoundary -layer 3 -rect 7.011 -0.150 7.029 20.130
createPhysicalPin wlt[64] -allowOutsideBoundary -layer 3 -rect 7.119 -0.150 7.137 20.130
createPhysicalPin wlt[65] -allowOutsideBoundary -layer 3 -rect 7.227 -0.150 7.245 20.130
createPhysicalPin wlt[66] -allowOutsideBoundary -layer 3 -rect 7.335 -0.150 7.353 20.130
createPhysicalPin wlt[67] -allowOutsideBoundary -layer 3 -rect 7.443 -0.150 7.461 20.130
createPhysicalPin wlt[68] -allowOutsideBoundary -layer 3 -rect 7.551 -0.150 7.569 20.130
createPhysicalPin wlt[69] -allowOutsideBoundary -layer 3 -rect 7.659 -0.150 7.677 20.130
createPhysicalPin wlt[70] -allowOutsideBoundary -layer 3 -rect 7.767 -0.150 7.785 20.130
createPhysicalPin wlt[71] -allowOutsideBoundary -layer 3 -rect 7.875 -0.150 7.893 20.130
createPhysicalPin wlt[72] -allowOutsideBoundary -layer 3 -rect 7.983 -0.150 8.001 20.130
createPhysicalPin wlt[73] -allowOutsideBoundary -layer 3 -rect 8.091 -0.150 8.109 20.130
createPhysicalPin wlt[74] -allowOutsideBoundary -layer 3 -rect 8.199 -0.150 8.217 20.130
createPhysicalPin wlt[75] -allowOutsideBoundary -layer 3 -rect 8.307 -0.150 8.325 20.130
createPhysicalPin wlt[76] -allowOutsideBoundary -layer 3 -rect 8.415 -0.150 8.433 20.130
createPhysicalPin wlt[77] -allowOutsideBoundary -layer 3 -rect 8.523 -0.150 8.541 20.130
createPhysicalPin wlt[78] -allowOutsideBoundary -layer 3 -rect 8.631 -0.150 8.649 20.130
createPhysicalPin wlt[79] -allowOutsideBoundary -layer 3 -rect 8.739 -0.150 8.757 20.130
createPhysicalPin wlt[80] -allowOutsideBoundary -layer 3 -rect 8.847 -0.150 8.865 20.130
createPhysicalPin wlt[81] -allowOutsideBoundary -layer 3 -rect 8.955 -0.150 8.973 20.130
createPhysicalPin wlt[82] -allowOutsideBoundary -layer 3 -rect 9.063 -0.150 9.081 20.130
createPhysicalPin wlt[83] -allowOutsideBoundary -layer 3 -rect 9.171 -0.150 9.189 20.130
createPhysicalPin wlt[84] -allowOutsideBoundary -layer 3 -rect 9.279 -0.150 9.297 20.130
createPhysicalPin wlt[85] -allowOutsideBoundary -layer 3 -rect 9.387 -0.150 9.405 20.130
createPhysicalPin wlt[86] -allowOutsideBoundary -layer 3 -rect 9.495 -0.150 9.513 20.130
createPhysicalPin wlt[87] -allowOutsideBoundary -layer 3 -rect 9.603 -0.150 9.621 20.130
createPhysicalPin wlt[88] -allowOutsideBoundary -layer 3 -rect 9.711 -0.150 9.729 20.130
createPhysicalPin wlt[89] -allowOutsideBoundary -layer 3 -rect 9.819 -0.150 9.837 20.130
createPhysicalPin wlt[90] -allowOutsideBoundary -layer 3 -rect 9.927 -0.150 9.945 20.130
createPhysicalPin wlt[91] -allowOutsideBoundary -layer 3 -rect 10.035 -0.150 10.053 20.130
createPhysicalPin wlt[92] -allowOutsideBoundary -layer 3 -rect 10.143 -0.150 10.161 20.130
createPhysicalPin wlt[93] -allowOutsideBoundary -layer 3 -rect 10.251 -0.150 10.269 20.130
createPhysicalPin wlt[94] -allowOutsideBoundary -layer 3 -rect 10.359 -0.150 10.377 20.130
createPhysicalPin wlt[95] -allowOutsideBoundary -layer 3 -rect 10.467 -0.150 10.485 20.130
createPhysicalPin wlt[96] -allowOutsideBoundary -layer 3 -rect 10.575 -0.150 10.593 20.130
createPhysicalPin wlt[97] -allowOutsideBoundary -layer 3 -rect 10.683 -0.150 10.701 20.130
createPhysicalPin wlt[98] -allowOutsideBoundary -layer 3 -rect 10.791 -0.150 10.809 20.130
createPhysicalPin wlt[99] -allowOutsideBoundary -layer 3 -rect 10.899 -0.150 10.917 20.130
createPhysicalPin wlt[100] -allowOutsideBoundary -layer 3 -rect 11.007 -0.150 11.025 20.130
createPhysicalPin wlt[101] -allowOutsideBoundary -layer 3 -rect 11.115 -0.150 11.133 20.130
createPhysicalPin wlt[102] -allowOutsideBoundary -layer 3 -rect 11.223 -0.150 11.241 20.130
createPhysicalPin wlt[103] -allowOutsideBoundary -layer 3 -rect 11.331 -0.150 11.349 20.130
createPhysicalPin wlt[104] -allowOutsideBoundary -layer 3 -rect 11.439 -0.150 11.457 20.130
createPhysicalPin wlt[105] -allowOutsideBoundary -layer 3 -rect 11.547 -0.150 11.565 20.130
createPhysicalPin wlt[106] -allowOutsideBoundary -layer 3 -rect 11.655 -0.150 11.673 20.130
createPhysicalPin wlt[107] -allowOutsideBoundary -layer 3 -rect 11.763 -0.150 11.781 20.130
createPhysicalPin wlt[108] -allowOutsideBoundary -layer 3 -rect 11.871 -0.150 11.889 20.130
createPhysicalPin wlt[109] -allowOutsideBoundary -layer 3 -rect 11.979 -0.150 11.997 20.130
createPhysicalPin wlt[110] -allowOutsideBoundary -layer 3 -rect 12.087 -0.150 12.105 20.130
createPhysicalPin wlt[111] -allowOutsideBoundary -layer 3 -rect 12.195 -0.150 12.213 20.130
createPhysicalPin wlt[112] -allowOutsideBoundary -layer 3 -rect 12.303 -0.150 12.321 20.130
createPhysicalPin wlt[113] -allowOutsideBoundary -layer 3 -rect 12.411 -0.150 12.429 20.130
createPhysicalPin wlt[114] -allowOutsideBoundary -layer 3 -rect 12.519 -0.150 12.537 20.130
createPhysicalPin wlt[115] -allowOutsideBoundary -layer 3 -rect 12.627 -0.150 12.645 20.130
createPhysicalPin wlt[116] -allowOutsideBoundary -layer 3 -rect 12.735 -0.150 12.753 20.130
createPhysicalPin wlt[117] -allowOutsideBoundary -layer 3 -rect 12.843 -0.150 12.861 20.130
createPhysicalPin wlt[118] -allowOutsideBoundary -layer 3 -rect 12.951 -0.150 12.969 20.130
createPhysicalPin wlt[119] -allowOutsideBoundary -layer 3 -rect 13.059 -0.150 13.077 20.130
createPhysicalPin wlt[120] -allowOutsideBoundary -layer 3 -rect 13.167 -0.150 13.185 20.130
createPhysicalPin wlt[121] -allowOutsideBoundary -layer 3 -rect 13.275 -0.150 13.293 20.130
createPhysicalPin wlt[122] -allowOutsideBoundary -layer 3 -rect 13.383 -0.150 13.401 20.130
createPhysicalPin wlt[123] -allowOutsideBoundary -layer 3 -rect 13.491 -0.150 13.509 20.130
createPhysicalPin wlt[124] -allowOutsideBoundary -layer 3 -rect 13.599 -0.150 13.617 20.130
createPhysicalPin wlt[125] -allowOutsideBoundary -layer 3 -rect 13.707 -0.150 13.725 20.130
createPhysicalPin wlt[126] -allowOutsideBoundary -layer 3 -rect 13.815 -0.150 13.833 20.130
createPhysicalPin wlt[127] -allowOutsideBoundary -layer 3 -rect 13.923 -0.150 13.941 20.130

# blprechtn pin
createPhysicalPin blprechtn[0] -allowOutsideBoundary -layer 3 -rect 14.244 -0.150 14.262 20.130

# yseltn pins
createPhysicalPin yseltn[0] -allowOutsideBoundary -layer 3 -rect 14.316 -0.150 14.334 20.130
createPhysicalPin yseltn[1] -allowOutsideBoundary -layer 3 -rect 14.352 -0.150 14.370 20.130
createPhysicalPin yseltn[2] -allowOutsideBoundary -layer 3 -rect 14.388 -0.150 14.406 20.130
createPhysicalPin yseltn[3] -allowOutsideBoundary -layer 3 -rect 14.424 -0.150 14.442 20.130

# yselt pins
createPhysicalPin yselt[0] -allowOutsideBoundary -layer 3 -rect 14.460 -0.150 14.478 20.130
createPhysicalPin yselt[1] -allowOutsideBoundary -layer 3 -rect 14.496 -0.150 14.514 20.130
createPhysicalPin yselt[2] -allowOutsideBoundary -layer 3 -rect 14.532 -0.150 14.550 20.130
createPhysicalPin yselt[3] -allowOutsideBoundary -layer 3 -rect 14.568 -0.150 14.586 20.130
# Control signal pins
createPhysicalPin wrena[0] -allowOutsideBoundary -layer 3 -rect 14.841 -0.150 14.859 20.130
createPhysicalPin saprechn[0] -allowOutsideBoundary -layer 3 -rect 14.913 -0.150 14.931 20.130
createPhysicalPin sae[0] -allowOutsideBoundary -layer 3 -rect 14.949 -0.150 14.967 20.130
createPhysicalPin wrenan[0] -allowOutsideBoundary -layer 3 -rect 14.985 -0.150 15.003 20.130
createPhysicalPin oeb_out[0] -allowOutsideBoundary -layer 3 -rect 15.820 -0.150 15.838 20.130
createPhysicalPin oe_out[0] -allowOutsideBoundary -layer 3 -rect 16.041 -0.150 16.059 20.130

# Address pins


# yselb pins
createPhysicalPin yselb[0] -allowOutsideBoundary -layer 3 -rect 16.194 -0.150 16.212 20.130
createPhysicalPin yselb[1] -allowOutsideBoundary -layer 3 -rect 16.230 -0.150 16.248 20.130
createPhysicalPin yselb[2] -allowOutsideBoundary -layer 3 -rect 16.266 -0.150 16.284 20.130
createPhysicalPin yselb[3] -allowOutsideBoundary -layer 3 -rect 16.302 -0.150 16.320 20.130

# yselbn pins
createPhysicalPin yselbn[0] -allowOutsideBoundary -layer 3 -rect 16.338 -0.150 16.356 20.130
createPhysicalPin yselbn[1] -allowOutsideBoundary -layer 3 -rect 16.374 -0.150 16.392 20.130
createPhysicalPin yselbn[2] -allowOutsideBoundary -layer 3 -rect 16.410 -0.150 16.428 20.130
createPhysicalPin yselbn[3] -allowOutsideBoundary -layer 3 -rect 16.446 -0.150 16.464 20.130

# blprechbn pin
createPhysicalPin blprechbn[0] -allowOutsideBoundary -layer 3 -rect 16.518 -0.150 16.536 20.130
# WLB (Word Line Bottom) pins
createPhysicalPin wlb[0] -allowOutsideBoundary -layer 3 -rect 16.839 -0.150 16.857 20.130
createPhysicalPin wlb[1] -allowOutsideBoundary -layer 3 -rect 16.947 -0.150 16.965 20.130
createPhysicalPin wlb[2] -allowOutsideBoundary -layer 3 -rect 17.055 -0.150 17.073 20.130
createPhysicalPin wlb[3] -allowOutsideBoundary -layer 3 -rect 17.163 -0.150 17.181 20.130
createPhysicalPin wlb[4] -allowOutsideBoundary -layer 3 -rect 17.271 -0.150 17.289 20.130
createPhysicalPin wlb[5] -allowOutsideBoundary -layer 3 -rect 17.379 -0.150 17.397 20.130
createPhysicalPin wlb[6] -allowOutsideBoundary -layer 3 -rect 17.487 -0.150 17.505 20.130
createPhysicalPin wlb[7] -allowOutsideBoundary -layer 3 -rect 17.595 -0.150 17.613 20.130
createPhysicalPin wlb[8] -allowOutsideBoundary -layer 3 -rect 17.703 -0.150 17.721 20.130
createPhysicalPin wlb[9] -allowOutsideBoundary -layer 3 -rect 17.811 -0.150 17.829 20.130
createPhysicalPin wlb[10] -allowOutsideBoundary -layer 3 -rect 17.919 -0.150 17.937 20.130
createPhysicalPin wlb[11] -allowOutsideBoundary -layer 3 -rect 18.027 -0.150 18.045 20.130
createPhysicalPin wlb[12] -allowOutsideBoundary -layer 3 -rect 18.135 -0.150 18.153 20.130
createPhysicalPin wlb[13] -allowOutsideBoundary -layer 3 -rect 18.243 -0.150 18.261 20.130
createPhysicalPin wlb[14] -allowOutsideBoundary -layer 3 -rect 18.351 -0.150 18.369 20.130
createPhysicalPin wlb[15] -allowOutsideBoundary -layer 3 -rect 18.459 -0.150 18.477 20.130
createPhysicalPin wlb[16] -allowOutsideBoundary -layer 3 -rect 18.567 -0.150 18.585 20.130
createPhysicalPin wlb[17] -allowOutsideBoundary -layer 3 -rect 18.675 -0.150 18.693 20.130
createPhysicalPin wlb[18] -allowOutsideBoundary -layer 3 -rect 18.783 -0.150 18.801 20.130
createPhysicalPin wlb[19] -allowOutsideBoundary -layer 3 -rect 18.891 -0.150 18.909 20.130
createPhysicalPin wlb[20] -allowOutsideBoundary -layer 3 -rect 18.999 -0.150 19.017 20.130
createPhysicalPin wlb[21] -allowOutsideBoundary -layer 3 -rect 19.107 -0.150 19.125 20.130
createPhysicalPin wlb[22] -allowOutsideBoundary -layer 3 -rect 19.215 -0.150 19.233 20.130
createPhysicalPin wlb[23] -allowOutsideBoundary -layer 3 -rect 19.323 -0.150 19.341 20.130
createPhysicalPin wlb[24] -allowOutsideBoundary -layer 3 -rect 19.431 -0.150 19.449 20.130
createPhysicalPin wlb[25] -allowOutsideBoundary -layer 3 -rect 19.539 -0.150 19.557 20.130
createPhysicalPin wlb[26] -allowOutsideBoundary -layer 3 -rect 19.647 -0.150 19.665 20.130
createPhysicalPin wlb[27] -allowOutsideBoundary -layer 3 -rect 19.755 -0.150 19.773 20.130
createPhysicalPin wlb[28] -allowOutsideBoundary -layer 3 -rect 19.863 -0.150 19.881 20.130
createPhysicalPin wlb[29] -allowOutsideBoundary -layer 3 -rect 19.971 -0.150 19.989 20.130
createPhysicalPin wlb[30] -allowOutsideBoundary -layer 3 -rect 20.079 -0.150 20.097 20.130
createPhysicalPin wlb[31] -allowOutsideBoundary -layer 3 -rect 20.187 -0.150 20.205 20.130
createPhysicalPin wlb[32] -allowOutsideBoundary -layer 3 -rect 20.295 -0.150 20.313 20.130
createPhysicalPin wlb[33] -allowOutsideBoundary -layer 3 -rect 20.403 -0.150 20.421 20.130
createPhysicalPin wlb[34] -allowOutsideBoundary -layer 3 -rect 20.511 -0.150 20.529 20.130
createPhysicalPin wlb[35] -allowOutsideBoundary -layer 3 -rect 20.619 -0.150 20.637 20.130
createPhysicalPin wlb[36] -allowOutsideBoundary -layer 3 -rect 20.727 -0.150 20.745 20.130
createPhysicalPin wlb[37] -allowOutsideBoundary -layer 3 -rect 20.835 -0.150 20.853 20.130
createPhysicalPin wlb[38] -allowOutsideBoundary -layer 3 -rect 20.943 -0.150 20.961 20.130
createPhysicalPin wlb[39] -allowOutsideBoundary -layer 3 -rect 21.051 -0.150 21.069 20.130
createPhysicalPin wlb[40] -allowOutsideBoundary -layer 3 -rect 21.159 -0.150 21.177 20.130
createPhysicalPin wlb[41] -allowOutsideBoundary -layer 3 -rect 21.267 -0.150 21.285 20.130
createPhysicalPin wlb[42] -allowOutsideBoundary -layer 3 -rect 21.375 -0.150 21.393 20.130
createPhysicalPin wlb[43] -allowOutsideBoundary -layer 3 -rect 21.483 -0.150 21.501 20.130
createPhysicalPin wlb[44] -allowOutsideBoundary -layer 3 -rect 21.591 -0.150 21.609 20.130
createPhysicalPin wlb[45] -allowOutsideBoundary -layer 3 -rect 21.699 -0.150 21.717 20.130
createPhysicalPin wlb[46] -allowOutsideBoundary -layer 3 -rect 21.807 -0.150 21.825 20.130
createPhysicalPin wlb[47] -allowOutsideBoundary -layer 3 -rect 21.915 -0.150 21.933 20.130
createPhysicalPin wlb[48] -allowOutsideBoundary -layer 3 -rect 22.023 -0.150 22.041 20.130
createPhysicalPin wlb[49] -allowOutsideBoundary -layer 3 -rect 22.131 -0.150 22.149 20.130
createPhysicalPin wlb[50] -allowOutsideBoundary -layer 3 -rect 22.239 -0.150 22.257 20.130
createPhysicalPin wlb[51] -allowOutsideBoundary -layer 3 -rect 22.347 -0.150 22.365 20.130
createPhysicalPin wlb[52] -allowOutsideBoundary -layer 3 -rect 22.455 -0.150 22.473 20.130
createPhysicalPin wlb[53] -allowOutsideBoundary -layer 3 -rect 22.563 -0.150 22.581 20.130
createPhysicalPin wlb[54] -allowOutsideBoundary -layer 3 -rect 22.671 -0.150 22.689 20.130
createPhysicalPin wlb[55] -allowOutsideBoundary -layer 3 -rect 22.779 -0.150 22.797 20.130
createPhysicalPin wlb[56] -allowOutsideBoundary -layer 3 -rect 22.887 -0.150 22.905 20.130
createPhysicalPin wlb[57] -allowOutsideBoundary -layer 3 -rect 22.995 -0.150 23.013 20.130
createPhysicalPin wlb[58] -allowOutsideBoundary -layer 3 -rect 23.103 -0.150 23.121 20.130
createPhysicalPin wlb[59] -allowOutsideBoundary -layer 3 -rect 23.211 -0.150 23.229 20.130
createPhysicalPin wlb[60] -allowOutsideBoundary -layer 3 -rect 23.319 -0.150 23.337 20.130
createPhysicalPin wlb[61] -allowOutsideBoundary -layer 3 -rect 23.427 -0.150 23.445 20.130
createPhysicalPin wlb[62] -allowOutsideBoundary -layer 3 -rect 23.535 -0.150 23.553 20.130
createPhysicalPin wlb[63] -allowOutsideBoundary -layer 3 -rect 23.643 -0.150 23.661 20.130
createPhysicalPin wlb[64] -allowOutsideBoundary -layer 3 -rect 23.751 -0.150 23.769 20.130
createPhysicalPin wlb[65] -allowOutsideBoundary -layer 3 -rect 23.859 -0.150 23.877 20.130
createPhysicalPin wlb[66] -allowOutsideBoundary -layer 3 -rect 23.967 -0.150 23.985 20.130
createPhysicalPin wlb[67] -allowOutsideBoundary -layer 3 -rect 24.075 -0.150 24.093 20.130
createPhysicalPin wlb[68] -allowOutsideBoundary -layer 3 -rect 24.183 -0.150 24.201 20.130
createPhysicalPin wlb[69] -allowOutsideBoundary -layer 3 -rect 24.291 -0.150 24.309 20.130
createPhysicalPin wlb[70] -allowOutsideBoundary -layer 3 -rect 24.399 -0.150 24.417 20.130
createPhysicalPin wlb[71] -allowOutsideBoundary -layer 3 -rect 24.507 -0.150 24.525 20.130
createPhysicalPin wlb[72] -allowOutsideBoundary -layer 3 -rect 24.615 -0.150 24.633 20.130
createPhysicalPin wlb[73] -allowOutsideBoundary -layer 3 -rect 24.723 -0.150 24.741 20.130
createPhysicalPin wlb[74] -allowOutsideBoundary -layer 3 -rect 24.831 -0.150 24.849 20.130
createPhysicalPin wlb[75] -allowOutsideBoundary -layer 3 -rect 24.939 -0.150 24.957 20.130
createPhysicalPin wlb[76] -allowOutsideBoundary -layer 3 -rect 25.047 -0.150 25.065 20.130
createPhysicalPin wlb[77] -allowOutsideBoundary -layer 3 -rect 25.155 -0.150 25.173 20.130
createPhysicalPin wlb[78] -allowOutsideBoundary -layer 3 -rect 25.263 -0.150 25.281 20.130
createPhysicalPin wlb[79] -allowOutsideBoundary -layer 3 -rect 25.371 -0.150 25.389 20.130
createPhysicalPin wlb[80] -allowOutsideBoundary -layer 3 -rect 25.479 -0.150 25.497 20.130
createPhysicalPin wlb[81] -allowOutsideBoundary -layer 3 -rect 25.587 -0.150 25.605 20.130
createPhysicalPin wlb[82] -allowOutsideBoundary -layer 3 -rect 25.695 -0.150 25.713 20.130
createPhysicalPin wlb[83] -allowOutsideBoundary -layer 3 -rect 25.803 -0.150 25.821 20.130
createPhysicalPin wlb[84] -allowOutsideBoundary -layer 3 -rect 25.911 -0.150 25.929 20.130
createPhysicalPin wlb[85] -allowOutsideBoundary -layer 3 -rect 26.019 -0.150 26.037 20.130
createPhysicalPin wlb[86] -allowOutsideBoundary -layer 3 -rect 26.127 -0.150 26.145 20.130
createPhysicalPin wlb[87] -allowOutsideBoundary -layer 3 -rect 26.235 -0.150 26.253 20.130
createPhysicalPin wlb[88] -allowOutsideBoundary -layer 3 -rect 26.343 -0.150 26.361 20.130
createPhysicalPin wlb[89] -allowOutsideBoundary -layer 3 -rect 26.451 -0.150 26.469 20.130
createPhysicalPin wlb[90] -allowOutsideBoundary -layer 3 -rect 26.559 -0.150 26.577 20.130
createPhysicalPin wlb[91] -allowOutsideBoundary -layer 3 -rect 26.667 -0.150 26.685 20.130
createPhysicalPin wlb[92] -allowOutsideBoundary -layer 3 -rect 26.775 -0.150 26.793 20.130
createPhysicalPin wlb[93] -allowOutsideBoundary -layer 3 -rect 26.883 -0.150 26.901 20.130
createPhysicalPin wlb[94] -allowOutsideBoundary -layer 3 -rect 26.991 -0.150 27.009 20.130
createPhysicalPin wlb[95] -allowOutsideBoundary -layer 3 -rect 27.099 -0.150 27.117 20.130
createPhysicalPin wlb[96] -allowOutsideBoundary -layer 3 -rect 27.207 -0.150 27.225 20.130
createPhysicalPin wlb[97] -allowOutsideBoundary -layer 3 -rect 27.315 -0.150 27.333 20.130
createPhysicalPin wlb[98] -allowOutsideBoundary -layer 3 -rect 27.423 -0.150 27.441 20.130
createPhysicalPin wlb[99] -allowOutsideBoundary -layer 3 -rect 27.531 -0.150 27.549 20.130
createPhysicalPin wlb[100] -allowOutsideBoundary -layer 3 -rect 27.639 -0.150 27.657 20.130
createPhysicalPin wlb[101] -allowOutsideBoundary -layer 3 -rect 27.747 -0.150 27.765 20.130
createPhysicalPin wlb[102] -allowOutsideBoundary -layer 3 -rect 27.855 -0.150 27.873 20.130
createPhysicalPin wlb[103] -allowOutsideBoundary -layer 3 -rect 27.963 -0.150 27.981 20.130
createPhysicalPin wlb[104] -allowOutsideBoundary -layer 3 -rect 28.071 -0.150 28.089 20.130
createPhysicalPin wlb[105] -allowOutsideBoundary -layer 3 -rect 28.179 -0.150 28.197 20.130
createPhysicalPin wlb[106] -allowOutsideBoundary -layer 3 -rect 28.287 -0.150 28.305 20.130
createPhysicalPin wlb[107] -allowOutsideBoundary -layer 3 -rect 28.395 -0.150 28.413 20.130
createPhysicalPin wlb[108] -allowOutsideBoundary -layer 3 -rect 28.503 -0.150 28.521 20.130
createPhysicalPin wlb[109] -allowOutsideBoundary -layer 3 -rect 28.611 -0.150 28.629 20.130
createPhysicalPin wlb[110] -allowOutsideBoundary -layer 3 -rect 28.719 -0.150 28.737 20.130
createPhysicalPin wlb[111] -allowOutsideBoundary -layer 3 -rect 28.827 -0.150 28.845 20.130
createPhysicalPin wlb[112] -allowOutsideBoundary -layer 3 -rect 28.935 -0.150 28.953 20.130
createPhysicalPin wlb[113] -allowOutsideBoundary -layer 3 -rect 29.043 -0.150 29.061 20.130
createPhysicalPin wlb[114] -allowOutsideBoundary -layer 3 -rect 29.151 -0.150 29.169 20.130
createPhysicalPin wlb[115] -allowOutsideBoundary -layer 3 -rect 29.259 -0.150 29.277 20.130
createPhysicalPin wlb[116] -allowOutsideBoundary -layer 3 -rect 29.367 -0.150 29.385 20.130
createPhysicalPin wlb[117] -allowOutsideBoundary -layer 3 -rect 29.475 -0.150 29.493 20.130
createPhysicalPin wlb[118] -allowOutsideBoundary -layer 3 -rect 29.583 -0.150 29.601 20.130
createPhysicalPin wlb[119] -allowOutsideBoundary -layer 3 -rect 29.691 -0.150 29.709 20.130
createPhysicalPin wlb[120] -allowOutsideBoundary -layer 3 -rect 29.799 -0.150 29.817 20.130
createPhysicalPin wlb[121] -allowOutsideBoundary -layer 3 -rect 29.907 -0.150 29.925 20.130
createPhysicalPin wlb[122] -allowOutsideBoundary -layer 3 -rect 30.015 -0.150 30.033 20.130
createPhysicalPin wlb[123] -allowOutsideBoundary -layer 3 -rect 30.123 -0.150 30.141 20.130
createPhysicalPin wlb[124] -allowOutsideBoundary -layer 3 -rect 30.231 -0.150 30.249 20.130
createPhysicalPin wlb[125] -allowOutsideBoundary -layer 3 -rect 30.339 -0.150 30.357 20.130
createPhysicalPin wlb[126] -allowOutsideBoundary -layer 3 -rect 30.447 -0.150 30.465 20.130
createPhysicalPin wlb[127] -allowOutsideBoundary -layer 3 -rect 30.555 -0.150 30.573 20.130

# Power pins
createPGPin VDD -geom M3 0.063 -0.150 0.081 20.130
add_shape -net VDD -layer M3 -rect {0.063 -0.150 0.081 20.130} -shape STRIPE
add_shape -net VDD -layer M3 -rect {14.085 -0.150 14.103 20.130} -shape STRIPE
add_shape -net VDD -layer M3 -rect {14.733 -0.150 14.823 20.130} -shape STRIPE
add_shape -net VDD -layer M3 -rect {16.677 -0.150 16.695 20.130} -shape STRIPE
add_shape -net VDD -layer M3 -rect {30.699 -0.150 30.717 20.130} -shape STRIPE

createPGPin VSS -geom M3 0.099 -0.150 0.117 20.130
add_shape -net VSS -layer M3 -rect {0.099 -0.150 0.117 20.130} -shape STRIPE
add_shape -net VSS -layer M3 -rect {14.031 -0.150 14.049 20.130} -shape STRIPE
add_shape -net VSS -layer M3 -rect {14.877 -0.150 14.895 20.130} -shape STRIPE
add_shape -net VSS -layer M3 -rect {15.273 -0.150 15.299 20.130} -shape STRIPE
add_shape -net VSS -layer M3 -rect {16.731 -0.150 16.749 20.130} -shape STRIPE
add_shape -net VSS -layer M3 -rect {30.663 -0.150 30.681 20.130} -shape STRIPE

# Define V2 vias for different stripe widths
add_via_definition -name V2_W18 -cut_layer V2 -cut_rects {{-0.009 -0.009 0.009 0.009}} -bottom_layer M2 -bottom_rects {{-0.014 -0.009 0.014 0.009}} -top_layer M3 -top_rects {{-0.009 -0.009 0.009 0.009}}
add_via_definition -name V2_W90 -cut_layer V2 -cut_rects {{-0.045 -0.009 0.045 0.009}} -bottom_layer M2 -bottom_rects {{-0.050 -0.009 0.050 0.009}} -top_layer M3 -top_rects {{-0.045 -0.009 0.045 0.009}}
add_via_definition -name V2_W26 -cut_layer V2 -cut_rects {{-0.013 -0.009 0.013 0.009}} -bottom_layer M2 -bottom_rects {{-0.018 -0.009 0.018 0.009}} -top_layer M3 -top_rects {{-0.013 -0.009 0.013 0.009}}

# V2 vias on power stripes
add_via -net VDD -pt {0.072 0.000} -via V2_W18
add_via -net VDD -pt {0.072 0.540} -via V2_W18
add_via -net VDD -pt {0.072 1.080} -via V2_W18
add_via -net VDD -pt {0.072 1.620} -via V2_W18
add_via -net VDD -pt {0.072 2.160} -via V2_W18
add_via -net VDD -pt {0.072 2.700} -via V2_W18
add_via -net VDD -pt {0.072 3.240} -via V2_W18
add_via -net VDD -pt {0.072 3.780} -via V2_W18
add_via -net VDD -pt {0.072 4.320} -via V2_W18
add_via -net VDD -pt {0.072 4.860} -via V2_W18
add_via -net VDD -pt {0.072 5.400} -via V2_W18
add_via -net VDD -pt {0.072 5.940} -via V2_W18
add_via -net VDD -pt {0.072 6.480} -via V2_W18
add_via -net VDD -pt {0.072 7.020} -via V2_W18
add_via -net VDD -pt {0.072 7.560} -via V2_W18
add_via -net VDD -pt {0.072 8.100} -via V2_W18
add_via -net VDD -pt {0.072 8.640} -via V2_W18
add_via -net VDD -pt {0.072 9.180} -via V2_W18
add_via -net VDD -pt {0.072 9.720} -via V2_W18
add_via -net VDD -pt {0.072 10.260} -via V2_W18
add_via -net VDD -pt {0.072 10.800} -via V2_W18
add_via -net VDD -pt {0.072 11.340} -via V2_W18
add_via -net VDD -pt {0.072 11.880} -via V2_W18
add_via -net VDD -pt {0.072 12.420} -via V2_W18
add_via -net VDD -pt {0.072 12.960} -via V2_W18
add_via -net VDD -pt {0.072 13.500} -via V2_W18
add_via -net VDD -pt {0.072 14.040} -via V2_W18
add_via -net VDD -pt {0.072 14.580} -via V2_W18
add_via -net VDD -pt {0.072 15.120} -via V2_W18
add_via -net VDD -pt {0.072 15.660} -via V2_W18
add_via -net VDD -pt {0.072 16.200} -via V2_W18
add_via -net VDD -pt {0.072 16.740} -via V2_W18
add_via -net VDD -pt {0.072 17.280} -via V2_W18
add_via -net VDD -pt {0.072 17.820} -via V2_W18
add_via -net VDD -pt {0.072 18.360} -via V2_W18
add_via -net VDD -pt {0.072 18.900} -via V2_W18
add_via -net VDD -pt {0.072 19.440} -via V2_W18
add_via -net VDD -pt {0.072 19.980} -via V2_W18
add_via -net VDD -pt {14.094 0.000} -via V2_W18
add_via -net VDD -pt {14.094 0.540} -via V2_W18
add_via -net VDD -pt {14.094 1.080} -via V2_W18
add_via -net VDD -pt {14.094 1.620} -via V2_W18
add_via -net VDD -pt {14.094 2.160} -via V2_W18
add_via -net VDD -pt {14.094 2.700} -via V2_W18
add_via -net VDD -pt {14.094 3.240} -via V2_W18
add_via -net VDD -pt {14.094 3.780} -via V2_W18
add_via -net VDD -pt {14.094 4.320} -via V2_W18
add_via -net VDD -pt {14.094 4.860} -via V2_W18
add_via -net VDD -pt {14.094 5.400} -via V2_W18
add_via -net VDD -pt {14.094 5.940} -via V2_W18
add_via -net VDD -pt {14.094 6.480} -via V2_W18
add_via -net VDD -pt {14.094 7.020} -via V2_W18
add_via -net VDD -pt {14.094 7.560} -via V2_W18
add_via -net VDD -pt {14.094 8.100} -via V2_W18
add_via -net VDD -pt {14.094 8.640} -via V2_W18
add_via -net VDD -pt {14.094 9.180} -via V2_W18
add_via -net VDD -pt {14.094 9.720} -via V2_W18
add_via -net VDD -pt {14.094 10.260} -via V2_W18
add_via -net VDD -pt {14.094 10.800} -via V2_W18
add_via -net VDD -pt {14.094 11.340} -via V2_W18
add_via -net VDD -pt {14.094 11.880} -via V2_W18
add_via -net VDD -pt {14.094 12.420} -via V2_W18
add_via -net VDD -pt {14.094 12.960} -via V2_W18
add_via -net VDD -pt {14.094 13.500} -via V2_W18
add_via -net VDD -pt {14.094 14.040} -via V2_W18
add_via -net VDD -pt {14.094 14.580} -via V2_W18
add_via -net VDD -pt {14.094 15.120} -via V2_W18
add_via -net VDD -pt {14.094 15.660} -via V2_W18
add_via -net VDD -pt {14.094 16.200} -via V2_W18
add_via -net VDD -pt {14.094 16.740} -via V2_W18
add_via -net VDD -pt {14.094 17.280} -via V2_W18
add_via -net VDD -pt {14.094 17.820} -via V2_W18
add_via -net VDD -pt {14.094 18.360} -via V2_W18
add_via -net VDD -pt {14.094 18.900} -via V2_W18
add_via -net VDD -pt {14.094 19.440} -via V2_W18
add_via -net VDD -pt {14.094 19.980} -via V2_W18
add_via -net VDD -pt {14.778 0.000} -via V2_W90
add_via -net VDD -pt {14.778 0.540} -via V2_W90
add_via -net VDD -pt {14.778 1.080} -via V2_W90
add_via -net VDD -pt {14.778 1.620} -via V2_W90
add_via -net VDD -pt {14.778 2.160} -via V2_W90
add_via -net VDD -pt {14.778 2.700} -via V2_W90
add_via -net VDD -pt {14.778 3.240} -via V2_W90
add_via -net VDD -pt {14.778 3.780} -via V2_W90
add_via -net VDD -pt {14.778 4.320} -via V2_W90
add_via -net VDD -pt {14.778 4.860} -via V2_W90
add_via -net VDD -pt {14.778 5.400} -via V2_W90
add_via -net VDD -pt {14.778 5.940} -via V2_W90
add_via -net VDD -pt {14.778 6.480} -via V2_W90
add_via -net VDD -pt {14.778 7.020} -via V2_W90
add_via -net VDD -pt {14.778 7.560} -via V2_W90
add_via -net VDD -pt {14.778 8.100} -via V2_W90
add_via -net VDD -pt {14.778 8.640} -via V2_W90
add_via -net VDD -pt {14.778 9.180} -via V2_W90
add_via -net VDD -pt {14.778 9.720} -via V2_W90
add_via -net VDD -pt {14.778 10.260} -via V2_W90
add_via -net VDD -pt {14.778 10.800} -via V2_W90
add_via -net VDD -pt {14.778 11.340} -via V2_W90
add_via -net VDD -pt {14.778 11.880} -via V2_W90
add_via -net VDD -pt {14.778 12.420} -via V2_W90
add_via -net VDD -pt {14.778 12.960} -via V2_W90
add_via -net VDD -pt {14.778 13.500} -via V2_W90
add_via -net VDD -pt {14.778 14.040} -via V2_W90
add_via -net VDD -pt {14.778 14.580} -via V2_W90
add_via -net VDD -pt {14.778 15.120} -via V2_W90
add_via -net VDD -pt {14.778 15.660} -via V2_W90
add_via -net VDD -pt {14.778 16.200} -via V2_W90
add_via -net VDD -pt {14.778 16.740} -via V2_W90
add_via -net VDD -pt {14.778 17.280} -via V2_W90
add_via -net VDD -pt {14.778 17.820} -via V2_W90
add_via -net VDD -pt {14.778 18.360} -via V2_W90
add_via -net VDD -pt {14.778 18.900} -via V2_W90
add_via -net VDD -pt {14.778 19.440} -via V2_W90
add_via -net VDD -pt {14.778 19.980} -via V2_W90
add_via -net VDD -pt {16.686 0.000} -via V2_W18
add_via -net VDD -pt {16.686 0.540} -via V2_W18
add_via -net VDD -pt {16.686 1.080} -via V2_W18
add_via -net VDD -pt {16.686 1.620} -via V2_W18
add_via -net VDD -pt {16.686 2.160} -via V2_W18
add_via -net VDD -pt {16.686 2.700} -via V2_W18
add_via -net VDD -pt {16.686 3.240} -via V2_W18
add_via -net VDD -pt {16.686 3.780} -via V2_W18
add_via -net VDD -pt {16.686 4.320} -via V2_W18
add_via -net VDD -pt {16.686 4.860} -via V2_W18
add_via -net VDD -pt {16.686 5.400} -via V2_W18
add_via -net VDD -pt {16.686 5.940} -via V2_W18
add_via -net VDD -pt {16.686 6.480} -via V2_W18
add_via -net VDD -pt {16.686 7.020} -via V2_W18
add_via -net VDD -pt {16.686 7.560} -via V2_W18
add_via -net VDD -pt {16.686 8.100} -via V2_W18
add_via -net VDD -pt {16.686 8.640} -via V2_W18
add_via -net VDD -pt {16.686 9.180} -via V2_W18
add_via -net VDD -pt {16.686 9.720} -via V2_W18
add_via -net VDD -pt {16.686 10.260} -via V2_W18
add_via -net VDD -pt {16.686 10.800} -via V2_W18
add_via -net VDD -pt {16.686 11.340} -via V2_W18
add_via -net VDD -pt {16.686 11.880} -via V2_W18
add_via -net VDD -pt {16.686 12.420} -via V2_W18
add_via -net VDD -pt {16.686 12.960} -via V2_W18
add_via -net VDD -pt {16.686 13.500} -via V2_W18
add_via -net VDD -pt {16.686 14.040} -via V2_W18
add_via -net VDD -pt {16.686 14.580} -via V2_W18
add_via -net VDD -pt {16.686 15.120} -via V2_W18
add_via -net VDD -pt {16.686 15.660} -via V2_W18
add_via -net VDD -pt {16.686 16.200} -via V2_W18
add_via -net VDD -pt {16.686 16.740} -via V2_W18
add_via -net VDD -pt {16.686 17.280} -via V2_W18
add_via -net VDD -pt {16.686 17.820} -via V2_W18
add_via -net VDD -pt {16.686 18.360} -via V2_W18
add_via -net VDD -pt {16.686 18.900} -via V2_W18
add_via -net VDD -pt {16.686 19.440} -via V2_W18
add_via -net VDD -pt {16.686 19.980} -via V2_W18
add_via -net VDD -pt {30.708 0.000} -via V2_W18
add_via -net VDD -pt {30.708 0.540} -via V2_W18
add_via -net VDD -pt {30.708 1.080} -via V2_W18
add_via -net VDD -pt {30.708 1.620} -via V2_W18
add_via -net VDD -pt {30.708 2.160} -via V2_W18
add_via -net VDD -pt {30.708 2.700} -via V2_W18
add_via -net VDD -pt {30.708 3.240} -via V2_W18
add_via -net VDD -pt {30.708 3.780} -via V2_W18
add_via -net VDD -pt {30.708 4.320} -via V2_W18
add_via -net VDD -pt {30.708 4.860} -via V2_W18
add_via -net VDD -pt {30.708 5.400} -via V2_W18
add_via -net VDD -pt {30.708 5.940} -via V2_W18
add_via -net VDD -pt {30.708 6.480} -via V2_W18
add_via -net VDD -pt {30.708 7.020} -via V2_W18
add_via -net VDD -pt {30.708 7.560} -via V2_W18
add_via -net VDD -pt {30.708 8.100} -via V2_W18
add_via -net VDD -pt {30.708 8.640} -via V2_W18
add_via -net VDD -pt {30.708 9.180} -via V2_W18
add_via -net VDD -pt {30.708 9.720} -via V2_W18
add_via -net VDD -pt {30.708 10.260} -via V2_W18
add_via -net VDD -pt {30.708 10.800} -via V2_W18
add_via -net VDD -pt {30.708 11.340} -via V2_W18
add_via -net VDD -pt {30.708 11.880} -via V2_W18
add_via -net VDD -pt {30.708 12.420} -via V2_W18
add_via -net VDD -pt {30.708 12.960} -via V2_W18
add_via -net VDD -pt {30.708 13.500} -via V2_W18
add_via -net VDD -pt {30.708 14.040} -via V2_W18
add_via -net VDD -pt {30.708 14.580} -via V2_W18
add_via -net VDD -pt {30.708 15.120} -via V2_W18
add_via -net VDD -pt {30.708 15.660} -via V2_W18
add_via -net VDD -pt {30.708 16.200} -via V2_W18
add_via -net VDD -pt {30.708 16.740} -via V2_W18
add_via -net VDD -pt {30.708 17.280} -via V2_W18
add_via -net VDD -pt {30.708 17.820} -via V2_W18
add_via -net VDD -pt {30.708 18.360} -via V2_W18
add_via -net VDD -pt {30.708 18.900} -via V2_W18
add_via -net VDD -pt {30.708 19.440} -via V2_W18
add_via -net VDD -pt {30.708 19.980} -via V2_W18
add_via -net VSS -pt {0.108 0.270} -via V2_W18
add_via -net VSS -pt {0.108 0.810} -via V2_W18
add_via -net VSS -pt {0.108 1.350} -via V2_W18
add_via -net VSS -pt {0.108 1.890} -via V2_W18
add_via -net VSS -pt {0.108 2.430} -via V2_W18
add_via -net VSS -pt {0.108 2.970} -via V2_W18
add_via -net VSS -pt {0.108 3.510} -via V2_W18
add_via -net VSS -pt {0.108 4.050} -via V2_W18
add_via -net VSS -pt {0.108 4.590} -via V2_W18
add_via -net VSS -pt {0.108 5.130} -via V2_W18
add_via -net VSS -pt {0.108 5.670} -via V2_W18
add_via -net VSS -pt {0.108 6.210} -via V2_W18
add_via -net VSS -pt {0.108 6.750} -via V2_W18
add_via -net VSS -pt {0.108 7.290} -via V2_W18
add_via -net VSS -pt {0.108 7.830} -via V2_W18
add_via -net VSS -pt {0.108 8.370} -via V2_W18
add_via -net VSS -pt {0.108 8.910} -via V2_W18
add_via -net VSS -pt {0.108 9.450} -via V2_W18
add_via -net VSS -pt {0.108 9.990} -via V2_W18
add_via -net VSS -pt {0.108 10.530} -via V2_W18
add_via -net VSS -pt {0.108 11.070} -via V2_W18
add_via -net VSS -pt {0.108 11.610} -via V2_W18
add_via -net VSS -pt {0.108 12.150} -via V2_W18
add_via -net VSS -pt {0.108 12.690} -via V2_W18
add_via -net VSS -pt {0.108 13.230} -via V2_W18
add_via -net VSS -pt {0.108 13.770} -via V2_W18
add_via -net VSS -pt {0.108 14.310} -via V2_W18
add_via -net VSS -pt {0.108 14.850} -via V2_W18
add_via -net VSS -pt {0.108 15.390} -via V2_W18
add_via -net VSS -pt {0.108 15.930} -via V2_W18
add_via -net VSS -pt {0.108 16.470} -via V2_W18
add_via -net VSS -pt {0.108 17.010} -via V2_W18
add_via -net VSS -pt {0.108 17.550} -via V2_W18
add_via -net VSS -pt {0.108 18.090} -via V2_W18
add_via -net VSS -pt {0.108 18.630} -via V2_W18
add_via -net VSS -pt {0.108 19.170} -via V2_W18
add_via -net VSS -pt {0.108 19.710} -via V2_W18
add_via -net VSS -pt {14.040 0.270} -via V2_W18
add_via -net VSS -pt {14.040 0.810} -via V2_W18
add_via -net VSS -pt {14.040 1.350} -via V2_W18
add_via -net VSS -pt {14.040 1.890} -via V2_W18
add_via -net VSS -pt {14.040 2.430} -via V2_W18
add_via -net VSS -pt {14.040 2.970} -via V2_W18
add_via -net VSS -pt {14.040 3.510} -via V2_W18
add_via -net VSS -pt {14.040 4.050} -via V2_W18
add_via -net VSS -pt {14.040 4.590} -via V2_W18
add_via -net VSS -pt {14.040 5.130} -via V2_W18
add_via -net VSS -pt {14.040 5.670} -via V2_W18
add_via -net VSS -pt {14.040 6.210} -via V2_W18
add_via -net VSS -pt {14.040 6.750} -via V2_W18
add_via -net VSS -pt {14.040 7.290} -via V2_W18
add_via -net VSS -pt {14.040 7.830} -via V2_W18
add_via -net VSS -pt {14.040 8.370} -via V2_W18
add_via -net VSS -pt {14.040 8.910} -via V2_W18
add_via -net VSS -pt {14.040 9.450} -via V2_W18
add_via -net VSS -pt {14.040 9.990} -via V2_W18
add_via -net VSS -pt {14.040 10.530} -via V2_W18
add_via -net VSS -pt {14.040 11.070} -via V2_W18
add_via -net VSS -pt {14.040 11.610} -via V2_W18
add_via -net VSS -pt {14.040 12.150} -via V2_W18
add_via -net VSS -pt {14.040 12.690} -via V2_W18
add_via -net VSS -pt {14.040 13.230} -via V2_W18
add_via -net VSS -pt {14.040 13.770} -via V2_W18
add_via -net VSS -pt {14.040 14.310} -via V2_W18
add_via -net VSS -pt {14.040 14.850} -via V2_W18
add_via -net VSS -pt {14.040 15.390} -via V2_W18
add_via -net VSS -pt {14.040 15.930} -via V2_W18
add_via -net VSS -pt {14.040 16.470} -via V2_W18
add_via -net VSS -pt {14.040 17.010} -via V2_W18
add_via -net VSS -pt {14.040 17.550} -via V2_W18
add_via -net VSS -pt {14.040 18.090} -via V2_W18
add_via -net VSS -pt {14.040 18.630} -via V2_W18
add_via -net VSS -pt {14.040 19.170} -via V2_W18
add_via -net VSS -pt {14.040 19.710} -via V2_W18
add_via -net VSS -pt {14.886 0.270} -via V2_W18
add_via -net VSS -pt {14.886 0.810} -via V2_W18
add_via -net VSS -pt {14.886 1.350} -via V2_W18
add_via -net VSS -pt {14.886 1.890} -via V2_W18
add_via -net VSS -pt {14.886 2.430} -via V2_W18
add_via -net VSS -pt {14.886 2.970} -via V2_W18
add_via -net VSS -pt {14.886 3.510} -via V2_W18
add_via -net VSS -pt {14.886 4.050} -via V2_W18
add_via -net VSS -pt {14.886 4.590} -via V2_W18
add_via -net VSS -pt {14.886 5.130} -via V2_W18
add_via -net VSS -pt {14.886 5.670} -via V2_W18
add_via -net VSS -pt {14.886 6.210} -via V2_W18
add_via -net VSS -pt {14.886 6.750} -via V2_W18
add_via -net VSS -pt {14.886 7.290} -via V2_W18
add_via -net VSS -pt {14.886 7.830} -via V2_W18
add_via -net VSS -pt {14.886 8.370} -via V2_W18
add_via -net VSS -pt {14.886 8.910} -via V2_W18
add_via -net VSS -pt {14.886 9.450} -via V2_W18
add_via -net VSS -pt {14.886 9.990} -via V2_W18
add_via -net VSS -pt {14.886 10.530} -via V2_W18
add_via -net VSS -pt {14.886 11.070} -via V2_W18
add_via -net VSS -pt {14.886 11.610} -via V2_W18
add_via -net VSS -pt {14.886 12.150} -via V2_W18
add_via -net VSS -pt {14.886 12.690} -via V2_W18
add_via -net VSS -pt {14.886 13.230} -via V2_W18
add_via -net VSS -pt {14.886 13.770} -via V2_W18
add_via -net VSS -pt {14.886 14.310} -via V2_W18
add_via -net VSS -pt {14.886 14.850} -via V2_W18
add_via -net VSS -pt {14.886 15.390} -via V2_W18
add_via -net VSS -pt {14.886 15.930} -via V2_W18
add_via -net VSS -pt {14.886 16.470} -via V2_W18
add_via -net VSS -pt {14.886 17.010} -via V2_W18
add_via -net VSS -pt {14.886 17.550} -via V2_W18
add_via -net VSS -pt {14.886 18.090} -via V2_W18
add_via -net VSS -pt {14.886 18.630} -via V2_W18
add_via -net VSS -pt {14.886 19.170} -via V2_W18
add_via -net VSS -pt {14.886 19.710} -via V2_W18
add_via -net VSS -pt {15.286 0.270} -via V2_W26
add_via -net VSS -pt {15.286 0.810} -via V2_W26
add_via -net VSS -pt {15.286 1.350} -via V2_W26
add_via -net VSS -pt {15.286 1.890} -via V2_W26
add_via -net VSS -pt {15.286 2.430} -via V2_W26
add_via -net VSS -pt {15.286 2.970} -via V2_W26
add_via -net VSS -pt {15.286 3.510} -via V2_W26
add_via -net VSS -pt {15.286 4.050} -via V2_W26
add_via -net VSS -pt {15.286 4.590} -via V2_W26
add_via -net VSS -pt {15.286 5.130} -via V2_W26
add_via -net VSS -pt {15.286 5.670} -via V2_W26
add_via -net VSS -pt {15.286 6.210} -via V2_W26
add_via -net VSS -pt {15.286 6.750} -via V2_W26
add_via -net VSS -pt {15.286 7.290} -via V2_W26
add_via -net VSS -pt {15.286 7.830} -via V2_W26
add_via -net VSS -pt {15.286 8.370} -via V2_W26
add_via -net VSS -pt {15.286 8.910} -via V2_W26
add_via -net VSS -pt {15.286 9.450} -via V2_W26
add_via -net VSS -pt {15.286 9.990} -via V2_W26
add_via -net VSS -pt {15.286 10.530} -via V2_W26
add_via -net VSS -pt {15.286 11.070} -via V2_W26
add_via -net VSS -pt {15.286 11.610} -via V2_W26
add_via -net VSS -pt {15.286 12.150} -via V2_W26
add_via -net VSS -pt {15.286 12.690} -via V2_W26
add_via -net VSS -pt {15.286 13.230} -via V2_W26
add_via -net VSS -pt {15.286 13.770} -via V2_W26
add_via -net VSS -pt {15.286 14.310} -via V2_W26
add_via -net VSS -pt {15.286 14.850} -via V2_W26
add_via -net VSS -pt {15.286 15.390} -via V2_W26
add_via -net VSS -pt {15.286 15.930} -via V2_W26
add_via -net VSS -pt {15.286 16.470} -via V2_W26
add_via -net VSS -pt {15.286 17.010} -via V2_W26
add_via -net VSS -pt {15.286 17.550} -via V2_W26
add_via -net VSS -pt {15.286 18.090} -via V2_W26
add_via -net VSS -pt {15.286 18.630} -via V2_W26
add_via -net VSS -pt {15.286 19.170} -via V2_W26
add_via -net VSS -pt {15.286 19.710} -via V2_W26
add_via -net VSS -pt {16.740 0.270} -via V2_W18
add_via -net VSS -pt {16.740 0.810} -via V2_W18
add_via -net VSS -pt {16.740 1.350} -via V2_W18
add_via -net VSS -pt {16.740 1.890} -via V2_W18
add_via -net VSS -pt {16.740 2.430} -via V2_W18
add_via -net VSS -pt {16.740 2.970} -via V2_W18
add_via -net VSS -pt {16.740 3.510} -via V2_W18
add_via -net VSS -pt {16.740 4.050} -via V2_W18
add_via -net VSS -pt {16.740 4.590} -via V2_W18
add_via -net VSS -pt {16.740 5.130} -via V2_W18
add_via -net VSS -pt {16.740 5.670} -via V2_W18
add_via -net VSS -pt {16.740 6.210} -via V2_W18
add_via -net VSS -pt {16.740 6.750} -via V2_W18
add_via -net VSS -pt {16.740 7.290} -via V2_W18
add_via -net VSS -pt {16.740 7.830} -via V2_W18
add_via -net VSS -pt {16.740 8.370} -via V2_W18
add_via -net VSS -pt {16.740 8.910} -via V2_W18
add_via -net VSS -pt {16.740 9.450} -via V2_W18
add_via -net VSS -pt {16.740 9.990} -via V2_W18
add_via -net VSS -pt {16.740 10.530} -via V2_W18
add_via -net VSS -pt {16.740 11.070} -via V2_W18
add_via -net VSS -pt {16.740 11.610} -via V2_W18
add_via -net VSS -pt {16.740 12.150} -via V2_W18
add_via -net VSS -pt {16.740 12.690} -via V2_W18
add_via -net VSS -pt {16.740 13.230} -via V2_W18
add_via -net VSS -pt {16.740 13.770} -via V2_W18
add_via -net VSS -pt {16.740 14.310} -via V2_W18
add_via -net VSS -pt {16.740 14.850} -via V2_W18
add_via -net VSS -pt {16.740 15.390} -via V2_W18
add_via -net VSS -pt {16.740 15.930} -via V2_W18
add_via -net VSS -pt {16.740 16.470} -via V2_W18
add_via -net VSS -pt {16.740 17.010} -via V2_W18
add_via -net VSS -pt {16.740 17.550} -via V2_W18
add_via -net VSS -pt {16.740 18.090} -via V2_W18
add_via -net VSS -pt {16.740 18.630} -via V2_W18
add_via -net VSS -pt {16.740 19.170} -via V2_W18
add_via -net VSS -pt {16.740 19.710} -via V2_W18
add_via -net VSS -pt {30.672 0.270} -via V2_W18
add_via -net VSS -pt {30.672 0.810} -via V2_W18
add_via -net VSS -pt {30.672 1.350} -via V2_W18
add_via -net VSS -pt {30.672 1.890} -via V2_W18
add_via -net VSS -pt {30.672 2.430} -via V2_W18
add_via -net VSS -pt {30.672 2.970} -via V2_W18
add_via -net VSS -pt {30.672 3.510} -via V2_W18
add_via -net VSS -pt {30.672 4.050} -via V2_W18
add_via -net VSS -pt {30.672 4.590} -via V2_W18
add_via -net VSS -pt {30.672 5.130} -via V2_W18
add_via -net VSS -pt {30.672 5.670} -via V2_W18
add_via -net VSS -pt {30.672 6.210} -via V2_W18
add_via -net VSS -pt {30.672 6.750} -via V2_W18
add_via -net VSS -pt {30.672 7.290} -via V2_W18
add_via -net VSS -pt {30.672 7.830} -via V2_W18
add_via -net VSS -pt {30.672 8.370} -via V2_W18
add_via -net VSS -pt {30.672 8.910} -via V2_W18
add_via -net VSS -pt {30.672 9.450} -via V2_W18
add_via -net VSS -pt {30.672 9.990} -via V2_W18
add_via -net VSS -pt {30.672 10.530} -via V2_W18
add_via -net VSS -pt {30.672 11.070} -via V2_W18
add_via -net VSS -pt {30.672 11.610} -via V2_W18
add_via -net VSS -pt {30.672 12.150} -via V2_W18
add_via -net VSS -pt {30.672 12.690} -via V2_W18
add_via -net VSS -pt {30.672 13.230} -via V2_W18
add_via -net VSS -pt {30.672 13.770} -via V2_W18
add_via -net VSS -pt {30.672 14.310} -via V2_W18
add_via -net VSS -pt {30.672 14.850} -via V2_W18
add_via -net VSS -pt {30.672 15.390} -via V2_W18
add_via -net VSS -pt {30.672 15.930} -via V2_W18
add_via -net VSS -pt {30.672 16.470} -via V2_W18
add_via -net VSS -pt {30.672 17.010} -via V2_W18
add_via -net VSS -pt {30.672 17.550} -via V2_W18
add_via -net VSS -pt {30.672 18.090} -via V2_W18
add_via -net VSS -pt {30.672 18.630} -via V2_W18
add_via -net VSS -pt {30.672 19.170} -via V2_W18
add_via -net VSS -pt {30.672 19.710} -via V2_W18

setAnalysisMode -analysisType onChipVariation -cppr both

place_design
set_interactive_constraint_modes [all_constraint_modes]
set_sense -stop_propagation [get_pins u_phase_*/A]
set_interactive_constraint_modes {}
create_ccopt_clock_tree_spec
ccopt_design -cts
timeDesign -postCTS
optDesign -postCTS
sroute -connect corePin
routeDesign

addFiller -cell {DECAPx10_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {DECAPx6_ASAP7_75t_R   } -prefix FILLER_DECAP_
addFiller -cell {DECAPx4_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {TAPCELL_ASAP7_75t_R } -prefix FILLER_TAP_
addFiller -cell {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R } -prefix FILLER_

streamOut ctrl_decode.gds -mapFile /home/user1/Desktop/OpenFinRAM/build/tech/TechLib/asap7_fromAPR.layermap -libName DesignLib -merge { /home/user1/Desktop/OpenFinRAM/build/tech/gds/asap7sc7p5t_28_R_220121a.gds } -uniquifyCellNames -dieAreaAsBoundary -units 4000 -mode ALL
saveNetlist netlist_for_lvs.v -phys -excludeCellInst {FILLERxp5_ASAP7_75t_R FILLER_ASAP7_75t_R TAPCELL_ASAP7_75t_R TAPCELL_WITH_FILLER_ASAP7_75t_R} -excludeLeafCell

exit
